extends Node3D
## 入口：注册输入、搭建大厅、生成角色/相机/飞剑/木人桩/刀客/后处理/HUD。
## 命令行追加 `-- --shot` 会跑一段自动演示并截图到 res://_shots（3C 回归）；
## `-- --combat-shot` 跑近战演示（三连击、命中顿刀与碎块、弹反对刃、破防处决、跳斩、空中弹反）
## 并截图到 res://_shots/combat_feel_*。
## `-- --fx-shot` 跑飞行表现演示（筑基风丝、化身光剑起飞/巡航/现形、闪现）并截图到 res://_shots/fx_*。
## `-- --hitfx-shot` 把飞剑命中、近战分档命中、弹反、死亡特效并排放一遍并截图到 res://_shots/hitfx_*。
## `-- --air-shot` 跑 Shift 短按闪现 / 长按疾行、炼气残影闪现、结丹空格腾空与法术三段、俯冲落地，截图到 res://_shots/air_*。
## `-- --trailer` 录宣传片：炼气→大乘逐阶演示，逐帧存到 res://_shots/trailer/（见 trailer.gd，需配合 --fixed-fps 30）。
## `-- --realm-shot` 跑升阶突破（右侧毛笔题字 + 各境界突破特效）、完美闪避 → 瞬移斩、敌人碎裂消融，截图到 res://_shots/realm_*。
## `-- --boss-test` 剑冢 Boss 空战自检：走进剑冢 → 开战 → 打进二、三阶段 → 中弹 → 击败，打印各阶段弹数和状态；
## 有渲染时（非 --headless）顺带截图到 res://_shots/boss_*。
## `-- --meadow-shot` 跑择境传送门 → 选关 → 木兰草原：出生点、草地近景、低空 / 高空飞行、大乘高速巡航时的流式加载统计，
## 最后穿回程门回大厅；截图到 res://_shots/meadow_*。
##
## `-- --duel-shot` 跑空战斗法演示（R15 定妆、五段追身连击、击飞 → 瞬身追击 → 陨落砸地、蓄力崩拳、追身突进、
## 瞬身 / 护体 / 挨打、飞剑点射与三式剑诀），打印各步结算并截图到 res://_shots/duel_*。
##
## `-- --raid-shot` 跑搜打撤自检（进木兰草原 → 各区域风格 / 小怪 / Boss / 其他修士 → 拾取、背包、服丹 → 传送阵撤离结算），
## 打印各步状态和帧率并截图到 res://_shots/raid_*；加 `--touch` 看手机布局和手机画质档。
##
## 大厅西侧的择境传送门（level_portal.gd）：走进去弹出关卡选择（level_select.gd），选中后黑场切到关卡
## （目前只有木兰草原 meadow_level.gd）。切关时大厅整体停用（隐藏、停处理、关碰撞、敌人移出索敌分组），回来原样恢复。

const BLUR_SHADER := preload("res://shaders/speed_blur.gdshader")
const LINES_SHADER := preload("res://shaders/speed_lines.gdshader")     # 手机档：速度线 + 暗角（不读屏幕）
const WARP_SHADER := preload("res://shaders/impact_warp.gdshader")      # 手机档：冲击帧 / 空间扭曲（只在那零点几秒开）
const Swordsman := preload("res://scripts/swordsman.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Warm := preload("res://scripts/warmup.gd")
const CombatWord := preload("res://scripts/combat_word.gd")
const Trailer := preload("res://scripts/trailer.gd")
const BossArena := preload("res://scripts/boss_arena.gd")
const MeadowGen := preload("res://scripts/meadow_gen.gd")
const MeadowLevel := preload("res://scripts/meadow_level.gd")
const MeadowPreview := preload("res://scripts/meadow_preview.gd")
const LevelPortal := preload("res://scripts/level_portal.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const LevelSelect := preload("res://scripts/level_select.gd")
const AirFoe := preload("res://scripts/air_foe.gd")
const AirMoves := preload("res://scripts/air_moves.gd")
const SparZone := preload("res://scripts/spar_zone.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")
const Tribulation := preload("res://scripts/tribulation.gd")
const Net := preload("res://scripts/net.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const BlockPreview := preload("res://scripts/block_preview.gd")
const BlockWorld := preload("res://scripts/block_world.gd")
const FEEL := "combat_feel_"  # 近战演示截图前缀（不覆盖 3C 回归图和上一轮的 combat_ 图）
const FX := "fx_"             # 飞行表现演示截图前缀
const HITFX := "hitfx_"       # 打击特效对照截图前缀
const AIR := "air_"           # Shift 闪现 / 空战法术演示截图前缀

var player: Player
var cam: CameraRig
var swords: SwordManager
var hud: Hud
var duelist: Swordsman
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
var arena: BossArena
var hall: TestHall
var hall_portal: LevelPortal
var hub: Node3D           # 主城大厅（hub_hall.gd）：正常游玩开机先到这里；老的灰色大厅变成主城里的「试剑台」
## 当前关卡：木兰草原（主线大世界）是 MeadowLevel；门 2 / 3 的新图（沙海古墟 / 天工秘所）是 scripts/ex/ex_level.gd（按 id 建），
## 2026-11-25 主干解耦起里面跑的是大世界那套 raid_manager（元婴以上可入）。
## 不标类型：两种关卡的成员不一样，一律鸭子类型调用
var level = null
var _gate_from := 0            # 从主城哪道门进的关卡（回来落在那道门前）；-1 = 从天上的星球进的（回来落在主城南口）
var _sky_entry := false        # 2026-11-26 星球飞行：这次是从主城上空跳跃进的图——不走黑场；主角进了空间隧道（space_jump）才换图，到了以后闪白出现在出生点上空
var _level_id := ""            # 当前（或正在进入的）关卡 id：mulan / meadow / desert / lab
const EX_LEVEL_IDS := ["desert", "lab"]      # 新两关（建 ex_level 的那几张图）
const HARD_MIN_REALM := 3                    # 新两关的境界门槛：元婴（Realm.LIST[3]）——2026-11-26 起按图分：见 LEVEL_MIN_REALM
## 2026-12-09 涩谷（scripts/city/，用户：「将这个地图作为一个单独的关卡上传到游戏内，元婴可进」）：主城头顶第 5 颗星球，元婴进，单人、没有搜打撤管理器
const LEVEL_MIN_REALM := {"desert": 2, "lab": 3, "city": 3}   # 2026-11-26 星球飞行：沙海古墟结丹、天工秘所元婴（和 hub_planets.gd 的 PLANETS 一致）
const CITY_LEVEL := "res://scripts/city/city_level.gd"
const LEVEL_TITLES := {"mulan": "木兰草原", "meadow": "木兰草原", "desert": "沙海古墟", "lab": "天工秘所", "brawl": "万仙斗法场", "city": "涩谷",
		"tutor_basic": "教学场", "tutor_fajue": "教学场 · 法诀", "tutor_inherit": "教学场 · 上古传承"}
## 2026-12-08 新手教学（scripts/tutor/）：新号开机直接进教学场、法诀 / 传承开放时主城里问要不要学；tutor_hub.gd 在主城这一侧调度
const TUTOR_LEVEL := "res://scripts/tutor/tutor_level.gd"
var tutor_hub: Node = null
var level_ui: LevelSelect
var font: Font
var _hall_root: Node3D
var _hall_groups: Array = []   # 停用大厅时移出索敌分组的 [节点, 分组名]
var _switching := false
var _meadow_demo := false
var _blur_rect: ColorRect
var _blur_mat: ShaderMaterial
var _warp_rect: ColorRect      # 手机档才有：冲击帧 / 空间扭曲那一层
var _warp_mat: ShaderMaterial
var _fx_warm := 4              # 开头几帧两层都亮着（强度为零，看不出来）：把着色器先编好
var _mobile := false           # 手机画质档（触屏 / 网页版）
var _autotest := false
var _combat_demo := false
var _fx_demo := false
var _hitfx_demo := false
var _air_demo := false
var _realm_demo := false
var _trailer := false
var _boss_test := false
var _evc: Dictionary = {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_autotest = args.has("--shot")
	_combat_demo = args.has("--combat-shot")
	_fx_demo = args.has("--fx-shot")
	_hitfx_demo = args.has("--hitfx-shot")
	_air_demo = args.has("--air-shot")
	_realm_demo = args.has("--realm-shot")
	_trailer = args.has("--trailer")
	_boss_test = args.has("--boss-test")
	_meadow_demo = args.has("--meadow-shot")
	_duel_demo = args.has("--duel-shot")
	_raid_demo = args.has("--raid-shot")
	_touch = args.has("--touch") or DisplayServer.is_touchscreen_available()
	_mobile = _touch or OS.has_feature("web")
	if _mobile:
		_apply_mobile_tier()
	get_tree().node_added.connect(_keep_node_added)
	_warm = args.has("--warm") or ((_touch or OS.has_feature("web")) and not (_raid_demo or _duel_demo or _autotest or _combat_demo or _fx_demo
			or _hitfx_demo or _air_demo or _realm_demo or _trailer or _boss_test or _meadow_demo or _net_role() != ""))
	_setup_input()
	# 2026-11-26 上古传承的自检开关：--inherit-max（化龙满级满觉醒并装配）/ --inherit-grant=<id>[:lv[:aw]] / --inherit-mats=<n>（scripts/inherit/inherit_store.gd）
	var inh_cmd := str(preload("res://scripts/inherit/inherit_store.gd").apply_cmdline(preload("res://scripts/inherit/inherit_defs.gd").cmd_args()))      # 网页版正式页面默认送雷神（inherit_defs.web_default）
	if inh_cmd != "":
		print("[inherit] 自检开关：", inh_cmd)
	Sfx.root = self
	# 背景音乐 + 升级 / 技能 / 拾取这类事件音效的调度（2026-11-20，audio_director.gd；音频是生成服务出的，见 _tasks/audio_gen/prompts.md）
	var audio: Node = (load("res://scripts/audio_director.gd") as GDScript).new()
	audio.name = "AudioDirector"
	audio.set("main", self)
	add_child(audio)
	# 2026-11-24 用户：「所有的文字太素了，能不能来点风格化的字体，比如毛笔字这种效果」—— 界面正文统一走 ui_style.gd 的 kai()：
	# 桌面版是本机的毛笔字体（华文新魏，找不到退回楷体，见那边的 BODY_FACES），网页 / 手机是随包带的开源字体
	# 2026-12-08 起界面整身换成「晴空漫画」风（scripts/vivid/）：正文 = 粗黑体，标题 / 数字 = 得意黑（VK.title()）
	font = (load("res://scripts/vivid/vk.gd") as GDScript).call("body")
	Vfx.font = font

	_hall_root = Node3D.new()
	_hall_root.name = "HallRoot"
	add_child(_hall_root)
	hall = TestHall.new()
	hall.font = font
	_hall_root.add_child(hall)

	var vfx := Node3D.new()
	vfx.name = "Vfx"
	add_child(vfx)
	Vfx.root = vfx

	cam = CameraRig.new()
	cam.touch_mode = _touch
	cam.capture_mouse = not (_raid_demo or _touch or _duel_demo or _autotest or _combat_demo or _fx_demo or _hitfx_demo or _air_demo or _realm_demo or _trailer or _boss_test or _meadow_demo)
	if args.has("--hub-shot"):
		cam.capture_mouse = false
	add_child(cam)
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
	player.global_position = Vector3(0, 0.1, 0)
	cam.target = player

	# 老演示（--air-shot / 宣传片 / Boss 自检）里"按住攻击键 = 连发"照旧
	player.caster.demo_hold_attack = _air_demo or _trailer or _boss_test or _autotest or _realm_demo

	swords = SwordManager.new()
	swords.player = player
	add_child(swords)

	# 大厅里原来散着的木人桩、刀客、魔修、陪练木人、青禾：正常游玩不再放 —— 对手只在斗法台（spar_zone.gd）。
	# 老的自检 / 演示脚本还要用它们，那些模式下照旧放。
	var legacy := _autotest or _combat_demo or _fx_demo or _hitfx_demo or _air_demo or _realm_demo or _trailer or _boss_test \
			or _meadow_demo or _duel_demo or _raid_demo or _net_role() != ""
	if legacy:
		_spawn_enemies()
		# 3C 回归 / 飞行表现截图不放刀客，保证画面干净、与上一轮一致
		if not (_autotest or _fx_demo or _hitfx_demo or _air_demo):
			_spawn_duelists()
		# 空战对手：老的回归截图里不放
		if not (_autotest or _fx_demo or _hitfx_demo or _air_demo or _combat_demo or _realm_demo or _trailer or _boss_test or _meadow_demo):
			_spawn_air_foes()
	if not legacy or args.has("--zone"):
		spar = SparZone.new()
		spar.name = "SparZone"
		spar.player = player
		spar.font = font
		_hall_root.add_child(spar)
	_build_postfx()

	hud = Hud.new()
	hud.font = font
	hud.trailer = _trailer
	hud.touch = _touch
	add_child(hud)
	if _touch:
		# 桌面调试：鼠标当手指
		if not DisplayServer.is_touchscreen_available():
			Input.emulate_touch_from_mouse = true
		touch = TouchControls.new()
		touch.player = player
		touch.cam = cam
		touch.font = font
		add_child(touch)

	# 剑冢 Boss 空战（大厅东侧，见 boss_arena.gd）
	arena = BossArena.new()
	arena.player = player
	arena.cam = cam
	arena.hud = hud
	arena.font = font
	_hall_root.add_child(arena)

	# 择境传送门 + 关卡选择（老的回归截图 / 演示里不放，画面和以前一致）
	level_ui = LevelSelect.new()
	level_ui.font = font
	add_child(level_ui)
	net = Net.new()
	net.name = "Net"
	net.player = player
	add_child(net)
	net.room_closed.connect(_on_room_closed)
	level_ui.net = net
	level_ui.picked.connect(_enter_level)
	level_ui.closed.connect(_on_menu_closed)
	# 大厅底部的「一键服丹」（吃洞府仓库里的修为丹，只在大厅显示）——hall_pills.gd
	# （2026-11-24 搜打撤重构时去掉过；2026-11-25 主干解耦回到吃丹修仙，恢复）
	var hall_pills: CanvasLayer = preload("res://scripts/hall_pills.gd").new()
	hall_pills.name = "HallPills"
	hall_pills.set("main", self)
	hall_pills.set("player", player)
	hall_pills.set("font", font)
	hall_pills.set("touch", _touch)
	add_child(hall_pills)
	# 主城大厅（2026-11-20，hub_hall.gd）：正常游玩开机先到主城；自检 / 演示（上面的 legacy）照旧直接进老大厅。
	# `--old-hall` 强制走老流程；`--hub-shot` 是主城自己的自检
	if (not legacy or args.has("--hub-shot")) and not args.has("--old-hall"):
		hub = (load("res://scripts/hub_hall.gd") as GDScript).new()
		hub.name = "Hub"
		hub.set("player", player)
		hub.set("cam", cam)
		hub.set("font", font)
		hub.set("mobile", _mobile)
		hub.set("main", self)
		add_child(hub)
		hub.connect("gate_entered", _on_hub_gate)
		if ResourceLoader.exists("res://scripts/tutor/tutor_hub.gd"):
			tutor_hub = (load("res://scripts/tutor/tutor_hub.gd") as GDScript).new()
			tutor_hub.name = "TutorHub"
			tutor_hub.set("main", self)
			add_child(tutor_hub)
			if str(tutor_hub.get("boot_ch")) != "":
				level_ui._fade.color.a = 1.0      # 开机直接进教学场：别先露一眼主城
	if not (_duel_demo or _autotest or _fx_demo or _hitfx_demo or _air_demo or _combat_demo or _realm_demo or _trailer or _boss_test):
		hall_portal = LevelPortal.new()
		hall_portal.name = "HallPortal"
		hall_portal.font = font
		hall_portal.title = "择 境 门" if hub == null else "回 主 城"
		hall_portal.subtitle = "木兰草原" if hub == null else ""
		hall_portal.position = TestHall.PORTAL_POS
		hall_portal.rotation.y = PI * 0.5   # 门口朝 +X（出生点）
		# 2026-11-20 起门是一扇悬空的「宇宙之门」（星空门心，见 level_portal.gd），不再把大世界渲染进门里：
		# 原来这里要建一个预览世界（block_preview.gd）和一个只用来问高度的方块世界，现在都不用了
		hall_portal.entered.connect(_on_hall_portal)
		_hall_root.add_child(hall_portal)

	player.realm_changed.connect(_on_realm_changed)
	player.realm_ascended.connect(func(_i: int) -> void: hud.realm_up(player.realm))
	player.dun_changed.connect(swords.set_cloaked)  # 遁光：飞剑本体随主角一起隐藏/恢复
	player.melee.combat_event.connect(_on_combat_event)
	# 境界从洞府存档里读（搜打撤里渡劫成功会存下；自检 / 演示一律从炼气开始）——raid_profile.gd
	player.set_realm(preload("res://scripts/raid_profile.gd").boot_realm(), false)
	if hub != null:
		# 英雄只换招式 / 外观 / 打法，战斗数值跟存档境界走（2026-11-25 主干解耦，见 _tasks/decouple/CONTRACT.md 第 2 节）
		_apply_combat_mode("hub")
		_place_in_hub(hub.call("spawn_point"), 0.0)
	if _autotest or _combat_demo or _fx_demo or _hitfx_demo or _air_demo or _realm_demo or _trailer:
		swords.summon(true, true)  # 演示沿用以前"飞剑常驻"的画面
	if _autotest:
		_run_autotest()
	elif _combat_demo:
		_run_combat_demo()
	elif _fx_demo:
		_run_fx_demo()
	elif _hitfx_demo:
		_run_hitfx_demo()
	elif _air_demo:
		_run_air_demo()
	elif _realm_demo:
		_run_realm_demo()
	elif _boss_test:
		_run_boss_test()
	elif _meadow_demo:
		_run_meadow_demo()
	elif _net_role() != "":
		_run_net_demo(_net_role())
	elif _duel_demo and OS.get_cmdline_user_args().has("--trib"):
		_run_trib_demo()
	elif _duel_demo and OS.get_cmdline_user_args().has("--touch-test"):
		_run_touch_test()
	elif _duel_demo:
		_run_duel_demo()
	elif _raid_demo:
		_run_raid_demo()
	elif _trailer:
		var tr := Trailer.new()
		tr.m = self
		add_child(tr)
	elif args.has("--hub-shot") and hub != null:
		_run_hub_demo()
	elif args.has("--audio-test"):
		_run_audio_test()
	elif _warm:
		_boot_warm()
	if args.has("--hitch-probe"):
		# 「东西头一回进画面才现编着色器」的卡顿探针：开机流程和正式游玩一样，见 hitch_probe.gd
		add_child((load("res://scripts/hitch_probe.gd") as GDScript).new())
	if args.has("--qa-solid"):
		# 2026-11-23 关卡里方块摆出来的东西有没有碰撞（台基 / 墙 / 屋顶）：正常开机后自己进木兰草原测，见 solid_selftest.gd
		var sq: Node = (load("res://scripts/solid_selftest.gd") as GDScript).new()
		sq.set("m", self)
		add_child(sq)
	# 自检探针（正常开机流程 + 主城，探针自己进图）。2026-11-25 主干解耦：`--level-test desert|lab`（或 =desert）
	# 走新两关跑修仙玩法的自检 xiu_map_selftest.gd；搜打撤那几个（ex_selftest / ex_lobby_selftest / ex_boss_selftest）留在 extraction-pvp 分支
	for probe: Array in [["--level-test", "res://scripts/xiu_map_selftest.gd"], ["--level-shot", "res://scripts/ex/ex_level_shot.gd"],
			["--loot-test", "res://scripts/loot_fx_selftest.gd"],      # 2026-11-30 开箱爆出 / 拾取光圈 / 顶部获得提示
			["--note-test", "res://scripts/note_feed_selftest.gd"], ["--art-test", "res://scripts/art_selftest.gd"], ["--dmg-pop-test", "res://scripts/dmg_pop_selftest.gd"],      # 2026-12-09 右上角提示队列（击败 / 获得）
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
			["--city-entry", "res://scripts/city/city_boot.gd"],      # 2026-12-09 涩谷：主城第 5 颗星球进图 / 飞出回主城（网页版不能在命令行指定场景，正式开机走这里）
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
	if args.has("--hall-count"):
		# 自检：正常游玩时大厅里还剩哪些对手
		print("[hall] 木人桩 %d 刀客 %d 空战对手 %d 斗法台=%s 陪练=%s" % [get_tree().get_nodes_in_group("enemies").size(),
				get_tree().get_nodes_in_group("swordsmen").size(), get_tree().get_nodes_in_group("air_foes").size(), spar != null,
				spar.partner.display_name if spar != null else "无"])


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
		_keep_mat(gi.material_override)
		_keep_mat(gi.material_overlay)
		if gi is MeshInstance3D:
			var mi := gi as MeshInstance3D
			_keep_mesh(mi.mesh)
			for i in mi.get_surface_override_material_count():
				_keep_mat(mi.get_surface_override_material(i))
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
		_keep_mat(mesh.surface_get_material(i))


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
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	Vfx.lights = false
	Vfx.lite = true


func _fit_3d_scale() -> void:
	var h := float(get_window().size.y)
	var k := clampf(720.0 / maxf(h, 1.0), 0.5, 1.0)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--scale3d="):
			k = clampf(float(a.get_slice("=", 1)), 0.25, 1.0)
	get_viewport().scaling_3d_scale = k


## 开机预热（大厅）：黑幕后面把战斗里第一次会用到的着色器 / 特效都画一遍（见 warmup.gd），做完再亮场
func _boot_warm() -> void:
	player.process_mode = Node.PROCESS_MODE_DISABLED
	level_ui._fade.color.a = 1.0
	level_ui.set_loading("灵气汇聚中")
	await get_tree().process_frame
	await get_tree().process_frame
	await Warm.run(self, player, cam, "hall", func(t: String) -> void: level_ui.set_loading("灵气汇聚中 · " + t), null, [swords])
	level_ui.set_loading("")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	if tutor_hub != null and str(tutor_hub.get("boot_ch")) != "":
		return      # 接着进教学场（黑幕留着，进场那边自己揭开）
	await level_ui.fade(0.0, 0.5)


func _on_realm_changed(_idx: int) -> void:
	swords.apply_realm(player.realm)
	# 这个境界的三式剑诀名：字贴图先排队画好，第一次放招时不用现画
	CombatWord.queue_words(Realm.art_info(player.realm)["stages"])


## 战斗字：3D 发光毛笔字立在角色身边（见 combat_word.gd），敌方状态写在敌人头顶，自己的写在主角头顶
func _on_combat_event(kind: String, info: Dictionary) -> void:
	_evc[kind] = int(_evc.get(kind, 0)) + 1
	var head := player.center() + Vector3.UP * 1.35
	match kind:
		"parry":
			CombatWord.pop("弹反", info.get("contact", head) + Vector3.UP * 1.0, Color(1.0, 0.78, 0.35))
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
			CombatWord.pop("追身" if str(info.get("kind", "")) == "homing" else "瞬身追击", head,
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
		"air_grabbed":
			CombatWord.pop("被擒", head, Color(1.0, 0.45, 0.4), 1.0)
			CombatWord.pop("连点挣脱", head + Vector3.UP * 0.9, Color(1.0, 0.86, 0.45), 0.8)
		"air_grab_break":
			CombatWord.pop("挣开", head, Color(0.55, 0.9, 1.0), 1.0)
		"air_brawl":
			CombatWord.pop("拳劲对拼", (info.get("pos", head) as Vector3) + Vector3.UP * 2.2, Color(1.0, 0.85, 0.4), 1.4)
		"air_brawl_end":
			var bw := bool(info.get("win", false))
			CombatWord.pop("胜" if bw else "溃", (info.get("pos", head) as Vector3) + Vector3.UP * 1.8,
					Color(1.0, 0.82, 0.4) if bw else Color(1.0, 0.3, 0.25), 1.5)
		"air_break":
			CombatWord.pop("破防", (info.get("pos", head) as Vector3) + Vector3.UP * 1.4, Color(1.0, 0.32, 0.22), 1.2)
		"air_crushed":
			CombatWord.pop("破防", head, Color(1.0, 0.4, 0.25), 1.0)
		"air_burst":
			CombatWord.pop("挣脱", head, Color(0.55, 0.9, 1.0), 1.1)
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
	_key("toggle_auto", KEY_G)
	_key("summon", KEY_Q)  # 飞剑阵技能：逐柄召出 → 自动索敌；再按收起
	_key("ult", KEY_R)  # 大罡剑阵（大乘专属，见 gate_array.gd）
	_key("reset", KEY_BACKSPACE)  # 回出生点（R 让给大罡剑阵）
	_key("realm_prev", KEY_BRACKETLEFT)
	_key("realm_next", KEY_BRACKETRIGHT)
	# 万剑齐发：E；左键在空中照旧是万剑齐发，在地面归近战（见 SwordManager）
	_key("burst", KEY_E)
	# 近战：攻击 J / 左键；格挡·弹反 K / 右键
	_key("attack", KEY_J)
	_key("guard", KEY_K)
	if not _touch:
		# 触屏上不绑鼠标键：系统会把第一根手指（多半是摇杆那根）同时当成鼠标左键按下，
		# 绑了的话推着摇杆 = 一直按着「攻击」，空战里就会不停地蓄力
		_mouse("burst", MOUSE_BUTTON_LEFT)
		_mouse("attack", MOUSE_BUTTON_LEFT)
		_mouse("guard", MOUSE_BUTTON_RIGHT)
	# 空战：E 飞剑点射 / 长按连发；Z X C 三式剑诀（见 air_melee.gd）
	_key("air_shot", KEY_E)
	_key("skill_next", KEY_Z)   # 「诀」：三式剑诀按顺序轮放
	# 对波光柱 T；聚气（按住回灵力、攒觉醒槽，满了继续按 = 觉醒）V
	_key("gather", KEY_V)
	_key("fruit", KEY_X)   # 2026-11-26 化龙果实（英雄档；F 是飞，X 紧挨 Z）。`--no-fruit` 关掉（fruit_layer.gd 自己读）
	_key("bag", KEY_B)   # 搜打撤：背包
	# 2026-12-01 法诀（法术 build，scripts/fajue/）：点一下放诀链里的下一道。键盘 L（挨着 J 攻 / K 御）；鼠标党用中键
	_key("fajue", KEY_L)
	if not _touch:
		_mouse("fajue", MOUSE_BUTTON_MIDDLE)
	# 2026-12-03 武器：1 拳 / 2 剑 / 3 法诀，Tab = 下一把（触屏是右下的「换」：点一下下一把、长按出小轮盘）。
	# 自检 / 演示里的 GM 改境界数字键改成按住 Alt（见 _unhandled_input）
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
	# 改境界的 GM 键（[ ] / 数字键 / 触屏境±）只在自检 / 演示里有效，正式游玩不能自己改境界（境界要靠修为 + 渡劫）。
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
	elif gm and e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).physical_keycode
		if k >= KEY_1 and k <= KEY_8 and (e as InputEventKey).alt_pressed:
			# 数字键：往上跳境界也先渡对应的雷劫（测试雷劫用）；往下 / 原地是直接切
			if Tribulation.running:
				return
			if k - KEY_1 > player.realm_idx:
				_gm_breakthrough(k - KEY_1)
			else:
				player.set_realm(k - KEY_1)


## GM 升境界（] 键 / 触屏「境+」升一级；数字键 1-8 直接跳到那个境界）：和正常突破一样先渡目标境界的雷劫，
## 渡过了才升，渡劫失败就不升。往下降（「境-」、按比当前低的数字键）是直接切换，不走雷劫。
func _gm_breakthrough(to: int) -> void:
	if Tribulation.running or to > Realm.count() - 1 or to <= player.realm_idx or player.ult.active:
		return
	if level != null and level.raid != null:
		level.raid.gm_tribulation(to)   # 大世界里走搜打撤那套（怪定住、天色压暗、等级跟着走）
		return
	var tb := Tribulation.new()
	tb.player = player
	tb.cam = cam
	tb.realm_to = to
	tb.finished.connect(func(ok: bool, _perfect: int, _total: int) -> void:
		if ok:
			player.set_realm(to))
	add_child(tb)


# ---------- 木人桩 ----------

func _enemy(pos: Vector3, kind: int) -> void:
	var e := EnemyDummy.new()
	e.kind = kind
	e.position = pos
	_hall_root.add_child(e)


func _spawn_enemies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# 地面一圈
	for i in 10:
		var a := TAU * i / 10.0 + 0.3
		var r := rng.randf_range(8.0, 15.0)
		_enemy(Vector3(cos(a) * r, 0, sin(a) * r - 4.0), 0)
	# 近处浮空
	for i in 10:
		var a := rng.randf() * TAU
		var r := rng.randf_range(10.0, 38.0)
		_enemy(Vector3(cos(a) * r, rng.randf_range(5.0, 32.0), sin(a) * r), 1)
	# 巡游
	_enemy(Vector3(0, 2.0, -24.0), 2)
	_enemy(Vector3(18, 12.0, -6.0), 2)
	_enemy(Vector3(-18, 8.0, 6.0), 2)
	# 长廊上空：空战靶
	var z := 60.0
	while z <= 660.0:
		_enemy(Vector3(rng.randf_range(-14.0, 14.0), rng.randf_range(15.0, 60.0), -z), 1)
		_enemy(Vector3(rng.randf_range(-14.0, 14.0), rng.randf_range(15.0, 60.0), -z - 20.0), 1)
		z += 60.0


## 空战对手：出生点左前方半空一个不还手的陪练木人；右前方远处高空一个会追打、放剑气的魔修
func _spawn_air_foes() -> void:
	sandbag = _air_foe(Vector3(-9.0, 7.0, -13.0), "陪练木人", false, 1, 1500.0)
	foe = _air_foe(Vector3(20.0, 11.0, -34.0), "魔修·厉无咎", true, 0, 900.0)
	# 真人陪练：打法照着真人玩家来（连段、击飞追击、瞬身反打、对波），在出生点正后方的半空
	rival = _air_foe(Vector3(6.0, 9.0, 26.0), "陪练·青禾", true, 2, 1600.0)
	rival.pro = true
	rival.qi = Color(0.3, 0.95, 0.85)


func _air_foe(pos: Vector3, nm: String, ai: bool, style: int, hp: float) -> AirFoe:
	var e := AirFoe.new()
	e.player = player
	e.display_name = nm
	e.ai_enabled = ai
	e.style = style
	e.hp_max = hp
	e.position = pos
	_hall_root.add_child(e)
	return e


## 刀客：出生点正前方一个（走两步就会迎上来），右前方远一点再放一个，默认一对一
func _spawn_duelists() -> void:
	duelist = _duelist(Vector3(0, 0, -10.0), "刀客")
	_duelist(Vector3(10.0, 0, -17.0), "刀客·二")


func _duelist(pos: Vector3, nm: String) -> Swordsman:
	var e := Swordsman.new()
	e.player = player
	e.display_name = nm
	e.home_yaw = PI
	e.position = pos
	_hall_root.add_child(e)
	return e


# ---------- 择境：大厅 ⇄ 关卡 ----------

## id 为空 / mulan：开老的选关界面（木兰草原那张卡）；新图（desert / lab）：直接进那张图的入境页
func _open_level_select(id := "") -> void:
	if _switching or level != null:
		return
	Input.action_release("move_forward")
	# 2026-12-08 用户：「进入地图选择关卡的页面不需要的，这块可以去掉」——星球 / 门已经定了去哪张图，
	# 不再弹择境卡片页和入境页（组队人数 / 携带 / 开始匹配），直接走「开始匹配」那条路进图：
	# 人数用上次选的（默认独行），局域网里同图有房间就进去、没有就自己开，人不够 AI 道友补位（_matchmake）。
	# 没给图的（老大厅的宇宙之门、lan_selftest）照旧开老选关界面
	if id != "":
		_enter_direct(id)
		return
	level_ui.open()


## 直接进 id 那张图（不经过选关 / 入境页）：一局没结束、境界不够就在主城飘一行字挡下
func _enter_direct(id: String) -> void:
	var prof: GDScript = preload("res://scripts/raid_profile.gd")
	var err := ""
	if bool(prof.call("in_raid")):
		err = String(prof.get("RAID_LOCK")) if prof.get("RAID_LOCK") != null else "禁地之中，洞府里的东西动不了"
	if err == "":
		err = hard_level_lock(id)
	if err != "":
		if hub != null and hub.has_method("say"):
			hub.call("say", err, 2.6)
		return
	level_ui.mode = "match"
	_enter_level(id)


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
	preload("res://scripts/raid_profile.gd").set_weapon(id)


## 关卡里的背包面板开着没有（触屏层让出触摸用）：两种管理器都要有 hud.bag_open()，没有就当没开
func _level_bag_open() -> bool:
	if level == null:
		return false
	# 2026-11-24 REG（F_maps 请求，uxperf-2）：新图的大地图开着也让触屏层让位，touch.blocked 只由这里写（别并进 ex_hud.bag_open，M 要能合上地图）
	if level.has_method("big_map_open") and bool(level.call("big_map_open")):
		return true
	var rd: Variant = level.get("raid")
	if rd == null or not is_instance_valid(rd):
		return false
	var h: Variant = rd.get("hud")
	return h != null and is_instance_valid(h) and (h as Object).has_method("bag_open") and bool(h.call("bag_open"))


## 房主退出了：房间解散，回大厅
## 2026-11-20 七点之二：还在禁地里的人不再白打——当作被送出禁地，背包和心得照撤离成功结算（raid_manager.room_collapsed）
## by_host = false（没收到房主的关房通知就断了，多半是自己掉线）：不算撤离，按中途退出处理（raid_manager.room_lost）
func _on_room_closed(by_host := false) -> void:
	if level != null:
		var rd: Variant = level.get("raid")
		if rd != null and is_instance_valid(rd) and bool(rd.get("running")):
			rd.call("room_collapsed" if by_host else "room_lost")
			return
		_return_to_hall()


func _on_menu_closed() -> void:
	if cam.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
	hall.set_env_active(on)
	if hall_portal != null:
		hall_portal.preview_on = on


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


func _enter_level(_id: String) -> void:
	if _switching or level != null:
		return
	_switching = true
	if _id == "":
		_id = "mulan"
	_level_id = _id
	var is_ex: bool = EX_LEVEL_IDS.has(_id)
	var is_brawl := _id == "brawl"       # 2026-12-03 万仙斗法场（scripts/brawl/）：单人、不匹配、不建搜打撤管理器
	var is_tutor := _id.begins_with("tutor_")      # 2026-12-08 新手教学场（scripts/tutor/）：单人、不建搜打撤管理器
	var is_city := _id == "city"         # 2026-12-09 涩谷（scripts/city/）：单人、不建搜打撤管理器，往高空飞回主城
	var title: String = String(LEVEL_TITLES.get(_id, "禁地"))
	# 联机按地图分房（发现包 / 握手带地图 id，net.gd）：还连着别的图的房间就先走（自己是房主就先通知房里的人）
	if net.active and String(net.get("map_id")) != _id:
		if net.is_host:
			await net.close_room()
		else:
			net.leave()
	net.set("map_id", _id)
	var t0 := Time.get_ticks_msec()
	if not _sky_entry:
		await level_ui.fade(1.0, 0.45)
	level_ui.set_loading(title + " · 载入中")
	# 2026-11-24 F_ui（combat-4）：战斗档（英雄 / 旧版拳脚）要在建房 / 入房之前切好 —— net.host / net.join 当场把 _my_hero()（player.hero_id）
	# 和境界写进房间名单发给别人；以前切在后面，门 0 木兰草原的房间里别人看见的还是主城里选的英雄（苍鸿的皮肤 + 手里的剑）。
	# 黑场已经盖上了，这时候换不会被看见；入房失败退回主城时再切回主城档（见下面 join 失败那一支）
	var combat_set := hub != null or is_ex or is_brawl or is_tutor or is_city
	if combat_set:
		if not _sky_entry:
			player.force_ground()      # 飞进星球云层的：人还在云里飞着等匹配，别把他摔下去
		_apply_combat_mode()
	# 联机：先把房间建好 / 连上（要拿到房主给的种子才能建关卡）
	# 2026-11-20 七点之二：自己开的房间还开着（上一局撤出来时别人还在里面）——选匹配 / 建房就回到这间房；选单人才关掉它
	# 房里已经没别人了：关掉，照常匹配（不困在自己的空房里）
	var own_room: bool = net.active and net.is_host and net.players.size() > 1
	if net.active and net.is_host and not own_room:
		net.leave()
	if level_ui.mode == "solo" and net.active:
		await net.close_room()     # 先告诉房里的人「房间散了」再走
		own_room = false
	if own_room and (level_ui.mode == "match" or level_ui.mode == "host"):
		net.team_size = int(level_ui.team_size)     # 这次选的人数（进图时 net.enter_world 按它重新入队）
		level_ui.set_loading("回到你开的房间 · 房里 %d 人" % net.players.size())
	elif level_ui.mode == "match":
		await _matchmake()
	elif level_ui.mode == "host":
		if not net.host(int(level_ui.team_size)):
			level_ui.set_loading("建房失败（端口被占用？）· 改为单人进入")
			await get_tree().create_timer(1.2).timeout
	elif level_ui.mode == "join":
		level_ui.set_loading("正在加入 %s …" % level_ui.join_ip)
		var joined: bool = await net.join(str(level_ui.join_ip), int(level_ui.team_size))
		if not joined:
			level_ui.set_loading("加入失败：连不上 %s" % level_ui.join_ip)
			await get_tree().create_timer(1.6).timeout
			level_ui.set_loading("")
			level_ui.mode = "solo"
			if combat_set and hub != null:
				_apply_combat_mode()      # 没进成：回主城（和进图同一条路，境界 + 英雄）
			if cam.capture_mouse:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			if _sky_entry:
				_sky_entry = false
				await _sky_abort()
			else:
				await level_ui.fade(0.0, 0.4)
			_switching = false
			return
		level_ui.set_loading(title + " · 载入中")
	level_ui.mode = "solo"
	if _sky_entry:
		await _sky_cover()       # 云层：等云最浓（场景里什么都看不见）再换图
	player.force_ground()
	swords.dismiss_all()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_set_hall_active(false)
	if hub != null:
		hub.call("set_active", false)
		hud.lobby = false
	# 战斗档（存档境界 + 英雄）要赶在关卡 _ready（raid_manager 读境界）之前（2026-11-24 F_ui：挪到建房之前了，见上）
	if is_tutor:
		level = (load(TUTOR_LEVEL) as GDScript).new()
		level.name = "Tutor"
		level.set("chapter", _id.trim_prefix("tutor_"))
	elif is_brawl:
		level = (load("res://scripts/brawl/brawl_level.gd") as GDScript).new()
		level.name = "Brawl"
	elif is_city:
		level = (load(CITY_LEVEL) as GDScript).new()
		level.name = "City"
	elif is_ex:
		var ex_scr: GDScript = load("res://scripts/ex/ex_level.gd")
		level = ex_scr.new()
		level.name = "ExLevel_" + _id
		level.set("map_id", _id)
	else:
		level = MeadowLevel.new()
		level.name = "Meadow"
		level.raid_enabled = not _meadow_demo or _raid_demo
	level.set("player", player)
	level.set("cam", cam)
	level.set("font", font)
	level.set("mobile", _mobile)     # 触屏 / 网页版走手机画质档
	level.set("net", net)
	level.exit_requested.connect(_return_to_hall)
	add_child(level)
	if is_city:
		# 2026-12-09 涩谷 Boss 战（scripts/city_boss/，设计 _tasks/city_boss/DESIGN.md）：导演挂在关卡下，跟关卡一起删
		var cbd: Node = (load("res://scripts/city_boss/cb_director.gd") as GDScript).new()
		cbd.name = "CityBoss"
		cbd.set("main", self)
		level.add_child(cbd)
	player.global_position = level.spawn_point()
	if _sky_entry:
		# 载入期间就待在高空：身边没有地面 / 房子，满雾里只剩自己（到了以后雾散开，从高处看见地貌）
		# 关卡可以自己定这个高度（万仙斗法场：一睁眼就在乱战的高度上）
		player.global_position += Vector3(0.0, float(level.call("sky_arrive_h")) if level.has_method("sky_arrive_h") else SKY_ARRIVE_H, 0.0)
	player.velocity = Vector3.ZERO
	player.face_now(level.spawn_yaw())
	cam.snap(level.spawn_yaw(), CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	var waited: float = await level.prewarm()
	var rd: Variant = level.get("raid")
	if _warm:
		await Warm.run(self, player, cam, ("ex" if is_ex or is_brawl or is_tutor or is_city else ("raid" if rd != null else "meadow")),
				func(t: String) -> void: level_ui.set_loading(title + " · " + t), rd, [swords])
	# 正式关卡：收起键位说明和调试按钮
	hud.set_compact(rd != null or is_brawl or is_tutor or is_city)
	if touch != null:
		touch.compact = rd != null or is_brawl or is_tutor or is_city
	print("[%s] 载入 %.2fs（黑场起 %dms），%s" % [_id if is_brawl or is_city else ("ex" if is_ex else "meadow"), waited, Time.get_ticks_msec() - t0, String(level.stats_text()).replace("\n", " | ")])
	player.process_mode = Node.PROCESS_MODE_INHERIT
	level_ui.set_loading("")
	if cam.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _sky_entry:
		_sky_entry = false
		await _sky_arrive()
	else:
		await level_ui.fade(0.0, 0.7)
	_switching = false


## 2026-11-26 星球飞行：主城上空飞进某颗星球的大气层（hub_planets.gd 云盖满时调）。返回 false = 这会儿进不去（正在切换 / 境界不够），
## 星球那边会把云撤掉、把人推出去。木兰草原 / 沙海 / 天工走 _enter_level（一键匹配，人数沿用入境页上次选的）；试剑台是老大厅
func enter_from_sky(lid: String) -> bool:
	if _switching or level != null or level_ui.is_open():
		return false
	if hard_level_lock(lid) != "":
		if hub != null:
			hub.call("say", hard_level_lock(lid), 2.6)
		return false
	_sky_entry = true
	_gate_from = -1
	if lid == "test":
		_goto_test_hall()
		return true
	level_ui.mode = "solo" if lid == "city" else "match"      # 涩谷：单人（没有联机同步）
	_enter_level(lid)
	return true


## 2026-12-08 新手教学：进教学场的某一章（basic / fajue / inherit）。开机新号、主城问询卡、境界页「新手教学」都走这里。返回 false = 这会儿进不去
func enter_tutorial(ch := "basic") -> bool:
	if _switching or level != null or level_ui.is_open():
		return false
	_gate_from = -1
	level_ui.mode = "solo"
	_enter_level("tutor_" + ch)
	return true


## 2026-12-03 万仙斗法场：主城青龙擂外的黑洞（scripts/brawl/brawl_gate.gd）里钻进去时调；空间跳跃已经接着那个黑洞开了。
## 返回 false = 这会儿进不去（黑洞那边把跳跃撤掉）。单人进（不匹配），回来落在黑洞前（hub.return_point(-2)）
func enter_brawl() -> bool:
	if _switching or level != null or level_ui.is_open():
		return false
	_sky_entry = true
	_gate_from = -2
	level_ui.mode = "solo"
	_enter_level("brawl")
	return true


# ---------- 万仙斗法场：后台建好、一帧换场（2026-12-03 第三轮） ----------
# 用户：「进入斗法场的时候好卡，避免卡顿，可以不要用传送加载那套机制」。入口是主城南口正前方的宇宙之门（scripts/brawl/brawl_entry.gd），
# 出口是斗法场天上的透视天窗（brawl_exit.gd）。斗法场在主角逛主城时由这里后台建好（brawl_level 的 dormant 状态：藏着、停着、不进物理 / 组），
# 进门 = brawl_swap_in（一帧亮出来），飞进天窗 = brawl_swap_out（一帧藏回去、主角按门对门的变换搬回主城）。建好的那一份一直留着，下次进来接着打。

const BRAWL_SCRIPT := "res://scripts/brawl/brawl_level.gd"
const BRAWL_CLIPS := "res://scripts/brawl/brawl_clips.res"
var brawl_cache: Node3D = null
var _brawl_req := false


## 能不能开始后台建：正式游玩 / 斗法场自检才建（别的自检 / 演示不多占这份开销）；脚本和片段库先在后台线程读进来
func brawl_prebuild_ok() -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and not (a in ["--touch", "--warm", "--brawl-test", "--mobile"] or a.begins_with("--bt-")):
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
	lv.call("build", 4000 if OS.has_feature("web") else 2500)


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
	if _switching or level != null or hub == null:
		return false
	_switching = true
	var t0 := Time.get_ticks_msec()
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
	if net.active:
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
	print("[brawl] 进场：网络 %d ms · 切主城 %d ms · activate %d ms" % [t_act - t_net, 0, Time.get_ticks_msec() - t_act])
	player.global_position = lv.call("spawn_point") + Vector3(0.0, float(lv.call("sky_arrive_h")), 0.0)
	player.velocity = Vector3.ZERO
	var yaw := float(lv.call("spawn_yaw"))
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	var j := _space_jump()
	if j != null:
		j.call("_silent_air")      # 落在半空（乱战的高度），不放起飞特效
	# 网页 / 手机第一次进场要在光幕底下预热特效材质（约 2 秒，见 brawl_level.warm_frames）：给一行字，主角先别动
	if veil_text != null and not bool(lv.get("_warmed")) and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		veil_text.text = "万仙斗法场 · 凝神入场"
	lv.set("veil_text", veil_text)
	await lv.call("warm_frames")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	print("[brawl] 进场：等建场 %d ms，换场 + 预热 %d ms" % [waited, Time.get_ticks_msec() - t0 - waited])
	_switching = false
	return true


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
	Sfx.play("ascend", -14.0, 1.25)
	hub.call("say", "回到主城", 1.4)
	var e: Node = (hub.get("_root") as Node3D).get_node_or_null("BrawlEntry")
	if e != null:
		e.call("on_return")


const SKY_ARRIVE_H := 170.0    # 到了：放在出生点上空这么高（闪白后从高处看见地貌）

func _space_jump() -> Node:
	return get_node_or_null("SpaceJump")


## 等主角进了空间隧道（隧道把外面全挡住，这时才换图）；没有跳跃节点就当好了
func _sky_cover() -> void:
	var j := _space_jump()
	var t := 0.0
	while j != null and not bool(j.call("covered")) and t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()


## 没进成（加入房间失败退回主城）：收掉黑洞 / 隧道、主角交还玩家，星球和名字重新显示
func _sky_abort() -> void:
	var j := _space_jump()
	if j != null:
		j.call("abort")
	if hub != null and hub.get("planets") != null:
		(hub.get("planets") as Node).call("on_hub_active", true)


## 到了（关卡 / 试剑台已经载好、主角已经在出生点上空——试剑台在这里才抬）：隧道里转镜头加速、闪白、空间波动急停
func _sky_arrive(lift := false) -> void:
	player.process_mode = Node.PROCESS_MODE_INHERIT
	if lift:
		player.global_position += Vector3(0.0, SKY_ARRIVE_H, 0.0)
	var j := _space_jump()
	if j != null:
		await j.call("arrive")


## 一键匹配：先听一两秒局域网里有没有房间——有就进人最多的那间（房主按组队人数把人拼进没满的队）；
## 没有、或进不去，就自己开一间等别人进来；连房间都开不了（端口被占）先试试本机上的那间，再不行就单人。
## 队伍里缺的人进图后由 AI 道友补位（raid_manager.gd 的 _update_allies）。
func _matchmake() -> void:
	var size := int(level_ui.team_size)
	net.team_size = size
	var title: String = String(LEVEL_TITLES.get(_level_id, "禁地"))
	if OS.has_feature("web"):
		# 浏览器里没有局域网联机（不能开 UDP 端口）：直接单人进，队友由 AI 补位
		level_ui.set_loading(title + " · 载入中")
		return
	net.start_discovery()
	level_ui.set_loading("正在匹配道友 …")
	var wait := randf_range(1.6, 2.6)   # 错开一点：两个人同时点匹配时，后到的那个能看见先开的房间
	var t := 0.0
	# 2026-11-24 F_ui（net-6）：一直听到「同一张图」的房间为止 —— 以前听到任何一间就停，别的图的房间（门 0 的木兰草原、
	# 主城里挂着的研究所房）先到时，下面按图一筛全筛掉，同一张图两个人同时点匹配就各开一间
	while t < wait and not _any_room_for_map():
		await get_tree().process_frame
		t += get_process_delta_time()
	var best_ip := ""
	var best_n := -1
	for ip: String in net.rooms.keys():
		var n := int(net.rooms[ip]["count"])
		# 2026-11-24：只进同一张图的房间（老版本的包不带地图 id，当木兰草原）
		if not _room_for_map(net.rooms[ip]):
			continue
		if n < net.MAX_PLAYERS and n > best_n:
			best_n = n
			best_ip = ip
	net.stop_discovery()
	var joined := false
	if best_ip != "":
		level_ui.set_loading("匹配到 %d 位道友，正在入境 …" % best_n)
		joined = await net.join(best_ip, size, 4.0)
	if not joined and not net.host(size):
		joined = await net.join("127.0.0.1", size, 2.0)
	net.team_size = size
	var mates := (int(net.team_count()) - 1) if net.active else 0
	if size > 1:
		level_ui.set_loading("同队真人 %d 位 · AI 道友补位 %d 位" % [mates, maxi(size - 1 - mates, 0)])
		await get_tree().create_timer(0.7).timeout
	level_ui.set_loading(title + " · 载入中")
	print("[match] 组队人数 %d 联机=%s 房主=%s 房间 %d 人 同队真人 %d" % [size, net.active, net.is_host, net.players.size(), mates])


## 局域网里听到的这间房是不是这次要进的图（老版本的包不带地图 id，当木兰草原；meadow / mulan 是同一张）
func _room_for_map(info: Variant) -> bool:
	if not (info is Dictionary):
		return false
	var m := String((info as Dictionary).get("map", "mulan"))
	if m == _level_id:
		return true
	return (_level_id == "meadow" or _level_id == "mulan") and (m == "meadow" or m == "mulan")


func _any_room_for_map() -> bool:
	for ip: String in net.rooms.keys():
		if _room_for_map(net.rooms[ip]) and int((net.rooms[ip] as Dictionary).get("count", 0)) < net.MAX_PLAYERS:
			return true
	return false


func _return_to_hall() -> void:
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
	# 2026-11-20 七点之二：房主自己这局结束了，房里还有人就不散房（回主城照样当服务器，再入境回到这间房）；没人了才关
	var kept := false
	if net.active and net.is_host and net.players.size() > 1:
		net.keep_room()
		kept = true
	else:
		net.leave()
	hud.set_compact(false)
	if touch != null:
		touch.compact = false
	await get_tree().process_frame
	_level_id = ""
	if hub != null:
		_apply_combat_mode("hub")
		# -2 = 从万仙斗法场回来（2026-12-03 第三轮起正常是飞进天窗、不走这里）：落在南口那扇宇宙之门前、面朝门（北）
		_place_in_hub(hub.call("return_point", _gate_from), 0.0 if _gate_from < 0 else PI)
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
	if kept and hub != null:
		hub.call("say", "你的房间还开着：%d 位道友仍在禁地里 · 再入境回到这间房（房里没人了就重新匹配）" % (net.players.size() - 1), 4.0)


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


## 主城的拱门：0 木兰草原（旧版，开选关界面）、1 试剑台（去老大厅）、2 沙海古墟 / 3 天工秘所（2026-11-24 新图，直接开那张图的入境页）；
## 没开的门主城自己提示，不会发过来。门对应哪张图看 hub_hall.gd 的 GATES[i].level
func _on_hub_gate(i: int) -> void:
	if _switching or level != null:
		return
	if i == 1:
		_goto_test_hall()
		return
	var lid := "mulan"
	if hub != null and hub.has_method("gate_level"):
		lid = String(hub.call("gate_level", i))
	# 2026-11-25 主干解耦：新两关是元婴以上的高危禁地，境界不到不放行（主城门口也拦一道，这里兜底：别的入口 / 自检直接发门信号）
	var lock := hard_level_lock(lid)
	if lock != "":
		if hub != null and hub.has_method("say"):
			hub.call("say", lock, 2.6)
		return
	_gate_from = i
	_open_level_select(lid)


## 新两关的境界门槛：够了返回 ""，不够返回提示（主城门口 / 入境页 / 这里共用一个口径：存档境界 >= HARD_MIN_REALM）
func hard_level_lock(lid: String) -> String:
	if not EX_LEVEL_IDS.has(lid) and not LEVEL_MIN_REALM.has(lid):
		return ""
	var r := int(preload("res://scripts/raid_profile.gd").realm())
	var need := int(LEVEL_MIN_REALM.get(lid, HARD_MIN_REALM))
	if r >= need:
		return ""
	return "%s凶险 · %s期方可入内（你现在是%s期）" % [String(LEVEL_TITLES.get(lid, "禁地")),
			String(Realm.LIST[need]["name"]), String(Realm.LIST[clampi(r, 0, Realm.LIST.size() - 1)]["name"])]


## 老大厅里那扇宇宙之门：有主城时是「回主城」，没有（自检 / 演示）还是开选关界面
func _on_hall_portal() -> void:
	if hub != null:
		_goto_hub()
	else:
		_open_level_select()


func _goto_test_hall() -> void:
	if _switching or level != null:
		return
	_switching = true
	if _sky_entry:
		await _sky_cover()
	else:
		await level_ui.fade(1.0, 0.35)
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
	if _sky_entry:
		_sky_entry = false
		await _sky_arrive(true)
	else:
		await level_ui.fade(0.0, 0.45)
	_switching = false


func _goto_hub() -> void:
	if _switching or level != null or hub == null:
		return
	_switching = true
	await level_ui.fade(1.0, 0.35)
	swords.dismiss_all()
	_place_in_hub(hub.call("return_point", -1), 0.0)      # 2026-11-26：试剑台挂在天上了，回来落在主城南口
	await level_ui.fade(0.0, 0.45)
	_switching = false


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


func _process(dt: float) -> void:
	if _hx_on:
		_hx_tick()
	if _fp_on:
		_fp_tick()
	if _pf_on:
		_pf_tick()
	_keep_step()
	CombatWord.step()
	Combat.tick(dt)
	var mt: Variant = player.melee.target
	cam.focus = mt if player.melee.engaged() and is_instance_valid(mt) else null
	hud.refresh(player, swords)
	if touch != null:
		touch.blocked = Tribulation.running or _level_bag_open()
	_update_postfx(dt)


## 全屏后处理的参数。桌面档一层（speed_blur：径向拖影 + 速度线 + 冲击帧 + 扭曲）；
## 手机档拆成两层：速度线 / 暗角直接叠（不读屏幕），冲击帧 / 扭曲只在生效的那零点几秒才开
func _update_postfx(dt: float) -> void:
	var s := cam.blur_strength
	# 空间扭曲：交汇点投到屏幕；离得越近圈越大。没人再写就很快退掉
	var wk := Vfx.warp_k
	Vfx.warp_k = move_toward(Vfx.warp_k, 0.0, dt * 0.25)
	var fx: ShaderMaterial = _warp_mat if _mobile else _blur_mat
	fx.set_shader_parameter("impact", cam.impact_k)
	fx.set_shader_parameter("shatter_r", cam.impact_r)
	_blur_mat.set_shader_parameter("rush", cam.rush_view)
	if wk > 0.0005 and not cam.cam.is_position_behind(Vfx.warp_pos):
		var vs0 := get_viewport().get_visible_rect().size
		var sp := cam.cam.unproject_position(Vfx.warp_pos)
		fx.set_shader_parameter("warp_c", Vector2(sp.x / vs0.x, sp.y / vs0.y))
		fx.set_shader_parameter("warp_r", clampf(7.0 / maxf(cam.cam.global_position.distance_to(Vfx.warp_pos), 1.0), 0.1, 0.5))
		fx.set_shader_parameter("warp_k", wk)
	else:
		wk = 0.0
		fx.set_shader_parameter("warp_k", 0.0)
	var warm := _fx_warm > 0
	_fx_warm = maxi(_fx_warm - 1, 0)
	var lines_on := s > 0.01 or cam.rush_view > 0.01
	var warp_on := cam.impact_k > 0.01 or wk > 0.0005
	if _mobile:
		# 速度线要强度过了 0.25 才看得见，暗角也是慢慢起来的：太弱的时候这一层干脆不画
		_blur_rect.visible = s > 0.06 or cam.rush_view > 0.01 or warm
		_warp_rect.visible = warp_on or warm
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
		_blur_mat.set_shader_parameter("strength", s)
		_blur_mat.set_shader_parameter("center", c)
		_blur_mat.set_shader_parameter("tint", tint)
		if _mobile:
			_warp_mat.set_shader_parameter("center", c)
			_warp_mat.set_shader_parameter("tint", tint)


# ---------- 自动演示截图 ----------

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


## 镜头临时偏转 yaw_off 拍一张侧视，再转回去（只隔两帧，飞行方向几乎不受影响）
func _side_shot(tag: String, yaw_off: float) -> void:
	cam.yaw += yaw_off
	await get_tree().process_frame
	await get_tree().process_frame
	await _shot(tag)
	cam.yaw -= yaw_off


func _home() -> void:
	player.force_ground()
	player.global_position = Vector3(0, 0.1, 0)


func _run_autotest() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	await _wait(1.5)
	await _shot("01_lianqi_ground")

	# 主角近景：地面站立，多角度（先停掉自动出剑，画面里只留人和待命飞剑）
	swords.auto_attack = false
	await _wait(0.8)
	var views := [["front", PI, -0.1], ["front34", PI * 0.78, -0.2], ["side", PI * 0.5, -0.1],
			["back34", PI * 0.22, -0.3], ["back", 0.0, -0.26]]
	for v: Array in views:
		cam.snap(float(v[1]), float(v[2]), 2.4)
		await _wait(0.25)
		await _shot("hero_%s" % v[0])
	# 行走：朝镜头斜向走来，拍迈步摆臂
	cam.snap(PI * 0.8, -0.16, 3.2)
	Input.action_press("move_back")
	Input.action_press("move_right")
	await _wait(0.45)
	await _shot("hero_walk")
	Input.action_release("move_back")
	Input.action_release("move_right")
	await _wait(0.4)
	_home()
	cam.snap(0.0, -0.26, 6.5)
	swords.auto_attack = true

	player.set_realm(4)
	await _wait(1.6)
	await _shot("02_huashen_swords")

	# 出剑拖尾：万剑齐发，看剑光是否是一条条可读的细线
	player.set_realm(5)
	await _wait(0.6)
	swords.burst()
	await _wait(0.3)
	await _shot("04_strike_trails")
	cam.snap(0.7, -0.32, 11.0)
	swords.burst()
	await _wait(0.35)
	await _shot("04_strike_trails_wide")
	cam.snap(0.0, -0.26, 6.5)

	player.set_realm(0)
	await _wait(0.4)
	player.toggle_flight()
	Input.action_press("move_forward")
	await _wait(1.6)
	await _shot("03_lianqi_sword_ride")
	await _side_shot("03_lianqi_sword_ride_side", 1.25)
	Input.action_release("move_forward")
	player.toggle_flight()
	await _wait(1.0)

	# 结丹 / 元婴 / 炼虚 / 大乘：起飞、破空瞬间、巡航（背后 + 侧视）
	for idx: int in [2, 3, 5, 7]:
		_home()
		player.set_realm(idx)
		await _wait(0.8)
		player.toggle_flight()
		await _wait(0.4)
		await _shot("r%d_a_takeoff" % idx)
		await _wait(0.25)
		await _shot("r%d_a2_launch" % idx)
		Input.action_press("move_forward")
		await _wait(1.1)
		await _shot("r%d_b_cruise" % idx)
		await _side_shot("r%d_c_cruise_side" % idx, 1.05)
		Input.action_release("move_forward")
		player.toggle_flight()
		await _wait(1.2)
	get_tree().quit()


# ---------- 近战演示截图（-- --combat-shot） ----------

func _evn(kind: String) -> int:
	return int(_evc.get(kind, 0))


## 等到第 n0+1 次 kind 事件（返回是否等到）
func _wait_event(kind: String, n0: int, timeout := 3.0) -> bool:
	var t := 0.0
	while _evn(kind) == n0 and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
	if _evn(kind) == n0:
		print("[combat-shot] 未等到事件 ", kind)
	return _evn(kind) > n0


func _wait_until(cond: Callable, timeout := 3.0) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
	return cond.call()


## 两人面对面站好：主角在原点面朝 -Z，刀客在 dist 米外面朝主角
func _duel_reset(dist: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0, 0.02, 0)
	player.face_now(0.0)
	duelist.place(Vector3(0, 0, -dist), PI)


## 读招弹反（演示用"玩家"）：刀客出刀判定前 0.07s 点按格挡；hold=true 则一直按住
func _bot_parry(hold := false) -> void:
	await _wait_until(func() -> bool: return duelist.time_to_hit() <= 0.07, 3.0)
	player.melee.press_guard()
	if not hold:
		await _wait(0.05)
		player.melee.release_guard()


## 刀客出一招，主角读招弹反；先从主角身后拍刀客的前摇，再切到侧面拍对刃
func _parry_round(kind: int, dist: float, windup_t: float, tag: String) -> void:
	_duel_reset(dist)
	cam.snap(0.42, -0.14, 5.2)
	await _wait(0.45)
	duelist.force_attack(kind)
	await _wait_until(func() -> bool: return duelist.attack_time() >= windup_t)
	await _shot(FEEL + "%s_windup" % tag)
	cam.snap(PI * 0.5, -0.1, 4.3)
	var n := _evn("parry")
	_bot_parry()
	if await _wait_event("parry", n):
		await _shot(FEEL + "%s_parry_clash" % tag)
		await _wait(0.22)
		await _shot(FEEL + "%s_parry_after" % tag)
	await _wait(0.7)


## 三连击：每段拍蓄势/命中顿刀/收势关键姿势
func _combo_round(prefix: String) -> void:
	var m := player.melee
	_duel_reset(2.3)
	cam.snap(1.1, -0.16, 4.8)
	await _wait(0.5)
	var n := _evn("hit")
	m.press_attack()
	await _wait_until(func() -> bool: return m.attack_time() >= 0.11)
	await _shot("%s_a1_windup" % prefix)
	await _wait_event("hit", n)
	await _shot("%s_a1_hit" % prefix)
	await _wait_until(func() -> bool: return m.attack_time() >= 0.25)
	await _shot("%s_a1_pose" % prefix)
	n = _evn("hit")
	m.press_attack()
	await _wait_until(func() -> bool: return m.step == 1 and m.attack_time() >= 0.085)
	await _shot("%s_a2_windup" % prefix)
	await _wait_event("hit", n)
	await _shot("%s_a2_hit" % prefix)
	await _wait_until(func() -> bool: return m.step == 1 and m.attack_time() >= 0.24)
	await _shot("%s_a2_pose" % prefix)
	n = _evn("hit")
	m.press_attack()
	await _wait_until(func() -> bool: return m.step == 2 and m.attack_time() >= 0.3)
	await _shot("%s_a3_windup" % prefix)
	await _wait_event("hit", n)
	await _shot("%s_a3_impact" % prefix)
	await _wait_until(func() -> bool: return m.step == 2 and m.attack_time() >= 0.95)
	await _shot("%s_a3_finish" % prefix)
	await _wait(0.6)


## 单刀命中：顿刀那一帧 → 碎块飞出 → 碎块落地
func _debris_round() -> void:
	var m := player.melee
	duelist.demo_reset()
	_duel_reset(2.3)
	cam.snap(0.9, -0.24, 4.2)
	await _wait(1.6)  # 等连续受击计数清零，避免刀客格挡
	var nh := _evn("hit")
	m.press_attack()
	if await _wait_event("hit", nh):
		await _shot(FEEL + "15_hit_impact")
		await _wait(0.12)
		await _shot(FEEL + "16_debris_fly")
		await _wait(0.4)
		await _shot(FEEL + "17_debris_ground")
	await _wait(0.6)


## 跳跃攻击：落下来时的空中斩
func _jump_attack_round() -> void:
	var m := player.melee
	duelist.demo_reset()
	_duel_reset(2.4)
	cam.snap(1.2, -0.1, 5.8)
	await _wait(1.6)
	player.jump()
	await _wait_until(func() -> bool: return player.velocity.y < 0.0 and player.global_position.y < 1.1, 1.5)
	var nh := _evn("hit")
	m.press_attack()
	await _wait_until(func() -> bool: return m.attack_time() >= 0.09, 0.5)
	await _shot(FEEL + "40_jump_slash")
	if await _wait_event("hit", nh, 0.6):
		await _shot(FEEL + "41_jump_slash_hit")
	await _wait(1.3)


## 空中弹反：刀客上撩防空，主角跳起后在空中点按弹反，再空中反击
func _air_parry_round() -> void:
	var m := player.melee
	duelist.demo_reset()
	_duel_reset(2.4)
	cam.snap(PI * 0.5, -0.04, 5.6)
	await _wait(0.8)
	duelist.force_attack(Swordsman.A.RISE)
	await _wait_until(func() -> bool: return duelist.attack_time() >= 0.3, 1.0)
	player.jump()
	var np := _evn("parry")
	_bot_parry()
	if await _wait_event("parry", np, 1.5):
		await _shot(FEEL + "44_air_parry")
		await _wait(0.1)
		var nh := _evn("hit")
		m.press_attack()
		if await _wait_event("hit", nh, 1.0):
			await _shot(FEEL + "45_air_counter")
	await _wait(1.2)


func _run_combat_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	player.set_realm(2, false)
	duelist.ai_enabled = false
	duelist.block_chance = 0.0
	cam.focus_yaw = false
	cam.focus_mix = 0.5
	var m := player.melee

	# 0. 刀客进入 8m 内自动拔剑：戒备架势 + 飞剑收到背后
	_duel_reset(6.5)
	cam.snap(0.75, -0.2, 6.0)
	await _wait(1.4)
	await _shot(FEEL + "00_ready")
	# 放大一圈后的近战持剑（近景）
	cam.snap(0.95, -0.1, 2.6)
	await _wait(0.3)
	await _shot(FEEL + "00b_weapon")

	# 1. 挥空：干脆收招，只有剑光，没有火星、碎块和顿帧
	cam.snap(1.1, -0.16, 4.8)
	m.press_attack()
	await _wait_until(func() -> bool: return m.attack_time() >= 0.19)
	await _shot(FEEL + "01_whiff")
	await _wait(0.8)

	# 2. 三段连招
	await _combo_round(FEEL + "02")

	# 3. 读招弹反：横斩 / 刺击；中间穿插一次按住格挡
	await _parry_round(Swordsman.A.SWEEP, 2.1, 0.46, "03_sweep")
	if not duelist.is_broken():
		await _parry_round(Swordsman.A.THRUST, 2.6, 0.5, "04_thrust")
	if not duelist.is_broken():
		_duel_reset(2.1)
		cam.snap(PI * 0.5, -0.1, 4.3)
		await _wait(0.4)
		duelist.force_attack(Swordsman.A.SWEEP)
		await _wait_until(func() -> bool: return duelist.attack_time() >= 0.3)
		var nb := _evn("block")
		m.press_guard()
		if await _wait_event("block", nb):
			await _shot(FEEL + "05_block")
		await _wait(0.2)
		m.release_guard()
		await _wait(0.8)
	# 延迟重击：举刀悬停骗早弹，红光亮起后才落刀
	var tries := 0
	while not duelist.is_broken() and tries < 3:
		await _parry_round(Swordsman.A.HEAVY, 2.1, 0.75, "06_heavy" if tries == 0 else "06_heavy_%d" % tries)
		if not duelist.is_broken():
			await _combo_round(FEEL + "07_extra_%d" % tries)
		tries += 1

	# 4. 破防 → 处决
	await _wait_until(func() -> bool: return duelist.is_broken(), 1.0)
	await _wait(0.5)
	cam.snap(0.8, -0.18, 5.0)
	await _wait(0.1)
	await _shot(FEEL + "08_posture_break")
	var ne := _evn("execute")
	m.press_attack()
	if await _wait_event("execute", ne):
		await _shot(FEEL + "09_deathblow")
		await _wait(0.5)
		await _shot(FEEL + "10_deathblow_after")
	await _wait(1.2)
	await _shot(FEEL + "11_fallen")
	await _wait_until(func() -> bool: return not duelist.visual.visible, 2.0)
	await _wait(0.12)
	await _shot(FEEL + "11b_dissolve")

	# 5. 不防不弹：硬吃一刀（扣血、涨架势、主角身上崩出碎块）
	await _wait_until(func() -> bool: return duelist.is_alive() and duelist.visual.scale.x > 0.95, 6.0)
	_duel_reset(2.1)
	cam.snap(0.42, -0.14, 5.2)
	await _wait(0.4)
	var nh := _evn("hurt")
	duelist.force_attack(Swordsman.A.SWEEP)
	if await _wait_event("hurt", nh):
		await _shot(FEEL + "12_player_hit")
		await _wait(0.3)
		await _shot(FEEL + "12b_player_debris")
	await _wait(0.8)

	# 6. 打击感细节：单刀命中的顿刀 / 碎块飞出 / 碎块落地
	await _debris_round()
	# 7. 跳斩；空中弹反
	await _jump_attack_round()
	await _air_parry_round()

	# 8. 收剑起飞再落地：遁光规则不受影响，落地后重新拔剑
	duelist.demo_reset()
	_duel_reset(3.0)
	await _wait(0.6)
	player.toggle_flight()
	await _wait(0.35)
	await _shot(FEEL + "13_takeoff_sheathed")
	player.toggle_flight()
	await _wait(1.6)
	_duel_reset(3.0)
	cam.snap(0.75, -0.2, 6.0)
	await _wait(0.8)
	await _shot(FEEL + "14_landed_ready")
	print("[combat-shot] 事件计数 ", _evc)
	get_tree().quit()


# ---------- 飞行表现演示截图（-- --fx-shot） ----------

func _run_fx_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	await _wait(1.2)

	# 筑基御风：巡航时的风丝（背后 + 侧视）
	player.set_realm(1, false)
	await _wait(0.4)
	player.toggle_flight()
	await _wait(0.6)
	Input.action_press("move_forward")
	await _wait(1.4)
	await _shot(FX + "01_zhuji_cruise")
	await _side_shot(FX + "02_zhuji_cruise_side", 1.1)
	Input.action_release("move_forward")
	player.toggle_flight()
	await _wait(1.0)

	# 结丹：化作光剑起飞（化剑途中 → 光剑升空）
	_home()
	player.set_realm(2, false)
	cam.snap(0.9, -0.12, 5.0)
	await _wait(1.0)
	player.toggle_flight()
	await _wait(0.07)
	await _shot(FX + "03_jiedan_morph")
	await _wait_until(func() -> bool: return player.morph_k() >= 1.0, 1.0)
	await _wait(0.05)
	await _shot(FX + "04_jiedan_sword_rise")
	await _wait(0.6)
	cam.snap(0.0, CameraRig.PITCH_DEFAULT, 6.5)
	Input.action_press("move_forward")
	await _wait(1.0)
	await _shot(FX + "05_jiedan_cruise")
	await _side_shot(FX + "06_jiedan_cruise_side", 1.1)

	# 飞行跟随镜头俯仰：默认视角平飞，抬头爬升，低头俯冲
	var y0 := player.global_position.y
	await _wait(0.5)
	print("[fx-shot] 默认视角 0.5s 高度 %.1f -> %.1f" % [y0, player.global_position.y])
	y0 = player.global_position.y
	cam.pitch = 0.5
	await _wait(0.8)
	print("[fx-shot] 抬头 0.8s 高度 %.1f -> %.1f" % [y0, player.global_position.y])
	await _shot(FX + "07_pitch_up_climb")
	y0 = player.global_position.y
	cam.pitch = -0.9
	await _wait(0.5)
	print("[fx-shot] 低头 0.5s 高度 %.1f -> %.1f" % [y0, player.global_position.y])
	Input.action_release("move_forward")
	cam.pitch = CameraRig.PITCH_DEFAULT

	# 悬停：由光剑现形
	await _wait_until(func() -> bool: return player.morph_k() < 0.55, 3.0)
	await _shot(FX + "08_reappear")
	await _wait(0.5)
	player.toggle_flight()
	await _wait(1.5)

	# 闪现：结丹在地面横向闪现（侧视，朝 -Z 的空旷方向；+Z 方向 10m 处有方块会挡住）
	_home()
	cam.snap(PI * 0.5, -0.12, 8.0)
	await _wait(0.6)
	var p0 := player.global_position
	Input.action_press("move_right")
	player.blink()
	Input.action_release("move_right")
	await _wait(0.1)
	await _shot(FX + "09_blink_ground_mid")
	await _wait_until(func() -> bool: return not player.is_dashing(), 1.0)
	print("[fx-shot] 结丹闪现位移 %.1fm" % player.global_position.distance_to(p0))
	await _wait(0.05)
	await _shot(FX + "10_blink_ground_end")
	await _wait(1.0)

	# 闪现：大乘空中闪现（结丹起距离统一 8m，只是更快）
	_home()
	player.set_realm(7, false)
	cam.snap(0.0, CameraRig.PITCH_DEFAULT, 6.5)
	await _wait(0.6)
	player.toggle_flight()
	await _wait_until(func() -> bool: return player.morph_k() <= 0.0 and player.st == Player.St.FLY, 4.0)
	await _wait(0.3)
	cam.snap(PI * 0.5, -0.12, 9.0)
	await _wait(0.2)
	p0 = player.global_position
	Input.action_press("move_left")
	player.blink()
	Input.action_release("move_left")
	await _wait(0.06)
	await _shot(FX + "11_blink_air_mid")
	await _wait_until(func() -> bool: return not player.is_dashing(), 1.0)
	print("[fx-shot] 大乘闪现位移 %.1fm" % player.global_position.distance_to(p0))
	await _wait(0.03)
	await _shot(FX + "12_blink_air_end")
	await _wait(0.8)
	get_tree().quit()


# ---------- Shift 闪现 / 空战法术演示截图（-- --air-shot） ----------

## 模拟一次 Shift 按下 / 松开（走真实的输入事件，验证短按 / 长按判定）
func _shift(on: bool) -> void:
	_act("sprint", on)


func _act(action: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = on
	Input.parse_input_event(ev)


func _tap_shift_toward(move: String) -> void:
	Input.action_press(move)
	_shift(true)
	await _wait(0.08)
	_shift(false)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(move)


func _run_air_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	await _wait(1.2)

	# 炼气：短按 Shift 闪现（侧视，朝 -Z 的空旷方向），沿途留残影
	cam.snap(PI * 0.5, -0.12, 8.0)
	await _wait(0.5)
	var p0 := player.global_position
	await _tap_shift_toward("move_right")
	await _wait(0.04)
	await _shot(AIR + "01_lianqi_blink_ghosts")
	await _wait_until(func() -> bool: return not player.is_dashing(), 1.0)
	print("[air-shot] 炼气短按 Shift：闪现位移 %.1fm" % player.global_position.distance_to(p0))
	await _shot(AIR + "02_lianqi_blink_end")
	await _wait(0.6)

	# 长按 Shift：只疾行，松开也不闪现
	_home()
	await _wait(0.5)
	p0 = player.global_position
	_shift(true)
	await _wait(0.45)
	var sprint_on := player.sprinting()
	_shift(false)
	await _wait(0.2)
	print("[air-shot] 长按 Shift 0.45s：疾行=%s，松开后闪现=%s，位移 %.1fm" % [
		sprint_on, player.is_dashing(), player.global_position.distance_to(p0)])

	# 结丹：闪现统一 8m，化光剑
	player.set_realm(2, false)
	_home()
	await _wait(0.6)
	p0 = player.global_position
	await _tap_shift_toward("move_right")
	await _wait_until(func() -> bool: return not player.is_dashing(), 1.0)
	print("[air-shot] 结丹短按 Shift：闪现位移 %.1fm" % player.global_position.distance_to(p0))
	await _wait(0.6)

	# 结丹空战：空格腾空，镜头对准一个木桩
	_home()
	var tgt: EnemyDummy = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as EnemyDummy
		var dd := e.global_position.distance_to(player.global_position)
		if e.kind == 0 and dd > 10.0 and (tgt == null or dd < tgt.global_position.distance_to(player.global_position)):
			tgt = e
	var d := tgt.global_position - player.global_position
	cam.snap(atan2(-d.x, -d.z), CameraRig.PITCH_DEFAULT, 6.0)
	await _wait(0.8)
	var y0 := player.global_position.y
	_act("jump", true)
	await _wait(0.05)
	_act("jump", false)
	await _wait(0.08)
	await _shot(AIR + "03_takeoff")
	await _wait(0.5)
	print("[air-shot] 空格腾空：%s，高度 %.1f -> %.1f" % [player.state_text(), y0, player.global_position.y])
	var hp0 := tgt.hp

	# 三段：御剑三连刺 → 火球 → 剑火齐发（出招中预输入下一段）
	var c := player.caster
	c.press_attack()
	await _wait(0.1)
	await _shot(AIR + "04_s1_summon")
	await _wait(0.16)
	await _shot(AIR + "05_s1_swords_fly")
	c.press_attack()
	await _wait_until(func() -> bool: return c.step == 1, 1.0)
	await _wait(0.2)
	await _shot(AIR + "06_s2_fireball_fly")
	await _wait(0.22)
	await _shot(AIR + "07_s2_fireball_boom")
	c.press_attack()
	await _wait_until(func() -> bool: return c.step == 2, 1.0)
	await _wait(0.22)
	await _shot(AIR + "08_s3_charge")
	await _wait(0.3)
	await _shot(AIR + "09_s3_volley")
	await _wait(0.3)
	await _shot(AIR + "10_s3_boom")
	await _wait(0.3)
	await _shot(AIR + "11_s3_after")
	await _wait(0.4)
	print("[air-shot] 三段打完：木桩血量 %d -> %d（预期约 -%d），连段结束 step=%d" % [
		hp0, tgt.hp, int(float(player.realm["dmg"]) * (0.6 * 3 + 1.5 + 2.6 + 0.5 * 6)), c.step])

	# 低头俯冲：碰到地面即落地
	cam.pitch = -1.1
	Input.action_press("move_forward")
	var landed: bool = await _wait_until(func() -> bool: return player.st == Player.St.GROUND, 3.0)
	Input.action_release("move_forward")
	cam.pitch = CameraRig.PITCH_DEFAULT
	print("[air-shot] 低头俯冲：落地=%s，状态 %s，高度 %.2f" % [landed, player.state_text(), player.global_position.y])
	await _wait(0.1)
	await _shot(AIR + "12_landed")
	await _wait(0.5)
	get_tree().quit()


# ---------- 升阶 / 闪避 / 碎裂演示截图（-- --realm-shot） ----------

const REALM := "realm_"


func _run_realm_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	duelist.ai_enabled = false
	duelist.block_chance = 0.0
	cam.focus_yaw = false
	duelist.place(Vector3(0, 0, -14.0), PI)
	cam.snap(PI * 0.82, -0.1, 5.2)
	await _wait(1.0)

	# 1. 炼气 → 筑基：聚气 / 破境 / 题字书写中 / 题字写完 / 淡出
	player.set_realm(1)
	await _wait(0.25)
	await _shot(REALM + "01_zhuji_gather")
	await _wait(0.3)
	await _shot(REALM + "02_zhuji_burst")
	await _wait(0.55)
	await _shot(REALM + "03_zhuji_writing")
	await _wait(1.0)
	await _shot(REALM + "04_zhuji_full")
	await _wait(1.5)
	await _shot(REALM + "05_zhuji_fadeout")
	await _wait(1.0)

	# 2. 其余各阶：破境那一下 + 题字写完
	for idx: int in [2, 3, 4, 5, 6, 7]:
		player.set_realm(idx)
		await _wait(0.6)
		await _shot(REALM + "1%d_burst" % idx)
		await _wait(1.55)
		await _shot(REALM + "1%d_full" % idx)
		await _wait(1.6)

	# 3. 完美闪避 → 瞬移斩（结丹）
	player.set_realm(2, false)
	duelist.demo_reset()
	_duel_reset(2.1)
	cam.snap(PI * 0.5, -0.12, 6.0)
	await _wait(1.6)
	duelist.force_attack(Swordsman.A.SWEEP)
	await _wait_until(func() -> bool: return duelist.time_to_hit() <= 0.12, 3.0)
	var p0 := player.global_position
	Input.action_press("move_left")
	player.blink()
	Input.action_release("move_left")
	var ok := await _wait_event("perfect_dodge", 0, 1.0)
	await _wait(0.05)
	print("[realm-shot] 完美闪避=%s 闪避距离 %.1fm 时间流速 %.2f" % [ok, player.global_position.distance_to(p0), Engine.time_scale])
	await _shot(REALM + "20_perfect_dodge_slowmo")
	var nw := _evn("warp")
	player.melee.press_attack()
	var warped := await _wait_event("warp", nw, 1.0)
	await _wait(0.03)
	print("[realm-shot] 瞬移斩=%s 离刀客 %.1fm" % [warped, player.global_position.distance_to(duelist.global_position)])
	await _shot(REALM + "21_warp_strike")
	await _wait(0.6)

	# 4. 死亡碎裂 + 消融：刀客被斩 / 木桩被击碎
	duelist.demo_reset()
	_duel_reset(2.4)
	cam.snap(0.9, -0.2, 5.5)
	await _wait(0.5)
	duelist.begin_deathblow()
	duelist.deathblow_hit(Vector3(0, 0, -1))
	await _wait(0.5)
	await _shot(REALM + "30_shatter")
	await _wait(0.5)
	await _shot(REALM + "31_shatter_fall")
	await _wait(0.6)
	await _shot(REALM + "32_dissolve")
	await _wait(0.6)
	await _shot(REALM + "33_dissolve_late")
	var tgt: EnemyDummy = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as EnemyDummy
		if e.kind == 0 and (tgt == null or e.global_position.length() < tgt.global_position.length()):
			tgt = e
	var d := tgt.global_position - player.global_position
	cam.snap(atan2(-d.x, -d.z), -0.2, 4.0)
	player.global_position = tgt.global_position - d.normalized() * 3.0
	await _wait(0.4)
	tgt.take_hit(9999.0, d.normalized(), Realm.line_color(player.realm))
	await _wait(0.3)
	await _shot(REALM + "34_dummy_shatter")
	await _wait(1.1)
	await _shot(REALM + "35_dummy_dissolve")
	await _wait(0.5)
	get_tree().quit()


# ---------- 剑冢 Boss 空战自检（-- --boss-test） ----------

const BOSS_SHOT := "boss_"


## 有渲染才截图（--headless 下只跑逻辑、打印）
func _boss_shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _shot(BOSS_SHOT + tag)


func _boss_walk_in() -> bool:
	var to := arena.center() - player.global_position
	cam.snap(atan2(-to.x, -to.z), -0.1, 6.5)
	Input.action_press("move_forward")
	var ok: bool = await _wait_until(func() -> bool: return arena.active(), 12.0)
	Input.action_release("move_forward")
	return ok


func _boss_watch(tag: String, sec: float) -> void:
	var peak := 0
	var t := 0.0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
		peak = maxi(peak, arena.bullets.count())
		arena.hp = maxf(arena.hp, 40.0)  # 自检不让主角倒下
	print("[boss-test] %s：%.1fs 内同屏弹数峰值 %d，当前 %d，主角中弹 %d 次，护体 %d" % [
		tag, sec, peak, arena.bullets.count(), arena.hits, int(arena.hp)])


func _run_boss_test() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	player.set_realm(0, false)
	await _wait(0.8)
	var b := arena.boss
	print("[boss-test] Boss：%s · %s（%s）血量 %d，剑冢中心 %s，状态 %d" % [
		BossArena.Boss.TITLE, BossArena.Boss.NAME, BossArena.Boss.RANK, int(b.max_hp), arena.center(), b.state])

	# 0. 沉睡：入口处看立在剑冢正中的方块魔像
	player.force_ground()
	player.global_position = arena.entrance()
	var to0 := arena.center() - player.global_position
	cam.snap(atan2(-to0.x, -to0.z), 0.22, 9.0)
	await _wait(0.6)
	await _boss_shot("00_dormant")

	# 1. 炼气从入口走进赤线：自动压境元婴、切空战、镜头锁定、Boss 开场
	var ok := await _boss_walk_in()
	print("[boss-test] 走进赤线自动开战=%s 境界=%s 状态=%s 镜头锁定=%s" % [
		ok, player.realm["name"], player.state_text(), cam.lock == b])
	await _wait(1.6)
	await _boss_shot("01_intro_roar")
	await _wait(1.3)
	print("[boss-test] 首次开战登场题名=%s" % arena.ui._banner.visible)
	await _boss_shot("01b_name")
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT, 5.0)
	print("[boss-test] 开场结束，进入战斗=%s 镜头距离目标 %.1f" % [b.state == BossArena.Boss.S.FIGHT, cam.lock_zoom])

	# 2. 一阶：看一会儿弹幕（主角不动挨打，确认判定生效）
	await _boss_watch("一阶 " + b.phase_title(), 4.0)
	await _boss_shot("02_phase1")
	var tgt: Array = player.caster._pick()
	print("[boss-test] 空战法术自动索敌到 Boss=%s" % [tgt[0] == b])
	# 2b. 真打：元婴空战法术三段连按 4 秒（不走作弊伤害），看 Boss 掉血、估算整场用时
	var hp0 := b.hp
	var tt := 0.0
	while tt < 4.0:
		player.caster.press_attack()
		await _wait(0.2)
		tt += 0.2
		arena.hp = maxf(arena.hp, 40.0)
	await _wait(0.8)
	var dps := (hp0 - b.hp) / 4.8
	print("[boss-test] 法术真打 4s：Boss 血量 %d -> %d（约 %d/s，三段连按满血打完约 %ds，不算转阶段）" % [
		int(hp0), int(b.hp), int(dps), int(b.max_hp / maxf(dps, 1.0))])

	# 3. 护体打空 → 败 → 送回入口 → 再走进来重开
	arena.hp = 5.0
	arena._iframe = 0.0
	arena._on_bullet_hit(player.center(), Vector3.FORWARD, 10.0)
	print("[boss-test] 护体打空：战况=%d Boss 状态=%d" % [arena.state, b.state])
	await _wait(3.2)
	print("[boss-test] 送回入口：离剑冢中心 %.1fm（赤线 %.0fm）战况=%d" % [
		Vector2(player.global_position.x - arena.center().x, player.global_position.z - arena.center().z).length(),
		BossArena.TRIGGER_R, arena.state])
	ok = await _boss_walk_in()
	print("[boss-test] 再次走进赤线重开=%s" % ok)
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT, 6.0)
	print("[boss-test] 再次开战不再题名=%s" % (not arena.ui._banner.visible))

	# 4. 打到 70%：转二阶
	var dir := Vector3.FORWARD
	b.take_hit(b.max_hp * 0.5, dir, Color.WHITE)
	print("[boss-test] 一刀打掉 50%%：血量 %.0f%%（阶段闸门 70%%），状态=%d" % [b.hp_ratio() * 100.0, b.state])
	await _wait(1.0)
	await _boss_shot("03_shift")
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT, 5.0)
	await _boss_watch("二阶 " + b.phase_title(), 5.0)
	await _boss_shot("04_phase2")

	# 5. 打到 35%：转三阶
	b.take_hit(b.max_hp * 0.4, dir, Color.WHITE)
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT and b.phase == 2, 6.0)
	await _boss_watch("三阶 " + b.phase_title(), 6.0)
	await _boss_shot("05_phase3")

	# 6. 每一招单独放一遍，确认都能跑
	for p: String in ["fan", "ring", "swords", "orbs", "spiral", "curve", "wall", "rose"]:
		var n0: int = arena.bullets.count()
		var dur: float = b._cast(p)
		await _boss_watch("招式 %s（时长 %.1fs，出手前 %d 颗）" % [p, dur, n0], minf(dur, 2.0))
		await _boss_shot("06_" + p)

	# 7. 击败：碎裂、伏诛、HUD 大字；之后重新凝聚
	b.take_hit(b.max_hp, dir, Color.WHITE)
	print("[boss-test] 致命一击：Boss 状态=%d 可索敌=%s 弹幕清屏中 %d" % [b.state, b.alive, arena.bullets.count()])
	await _wait(1.2)
	await _boss_shot("07_dying")
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.DEAD, 6.0)
	await _boss_shot("08_shatter")
	print("[boss-test] 击败：Boss 状态=%d 战况=%d（3=胜）镜头锁定=%s" % [b.state, arena.state, cam.lock != null])
	await _wait(2.5)
	print("[boss-test] 击败 2.5s 后：镜头锁定=%s 弹数 %d" % [cam.lock != null, arena.bullets.count()])
	get_tree().quit()


# ---------- 打击特效对照截图（-- --hitfx-shot） ----------

func _run_hitfx_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	player.set_realm(4, false)
	cam.snap(0.0, -0.1, 5.0)
	await _wait(1.2)
	var c := Realm.line_color(player.realm)
	var r := cam.global_basis.x
	var f := -cam.global_basis.z
	f = Vector3(f.x, 0.0, f.z).normalized()
	var at := func(i: float) -> Vector3: return player.global_position + f * 2.0 + r * i * 1.6 + Vector3.UP * 1.2

	# 飞剑命中：三个不同方向
	Vfx.hit(at.call(-1.0), (f + r).normalized(), c)
	Vfx.hit(at.call(0.0), -r, c)
	Vfx.hit(at.call(1.0), (f - r + Vector3.UP * 0.5).normalized(), c)
	await _wait(0.06)
	await _shot(HITFX + "01_sword_hit_early")
	await _wait(0.16)
	await _shot(HITFX + "02_sword_hit_late")
	await _wait(0.8)

	# 近战分档：轻击 / 重击 / 下砸 / 处决
	var blade := Color(0.75, 0.88, 1.0)
	Vfx.impact(at.call(-1.5), r, blade, 0)
	Vfx.impact(at.call(-0.5), r, blade, 1)
	Vfx.impact(at.call(0.5), r, blade, 4)
	Vfx.impact(at.call(1.5), r, Color(0.95, 0.2, 0.15), 3)
	await _wait(0.08)
	await _shot(HITFX + "03_impact_early")
	await _wait(0.22)
	await _shot(HITFX + "04_impact_late")
	await _wait(0.8)

	# 弹反对刃
	Vfx.blade_clash(at.call(0.0), f, 1.0)
	await _wait(0.1)
	await _shot(HITFX + "05_parry_early")
	await _wait(0.3)
	await _shot(HITFX + "06_parry_late")
	await _wait(0.8)

	# 死亡：当场击碎（左）与倒地内爆（右，炸开对上 1.5s 时刻）
	Vfx.death_implode(at.call(1.0), Color(1.0, 0.22, 0.16))
	await _wait(0.6)
	await _shot(HITFX + "07_implode_gather")
	await _wait(Vfx.implode_lead() - 0.6)
	Vfx.death_burst(at.call(-1.0), c)
	await _wait(0.08)
	await _shot(HITFX + "08_death_pop")
	await _wait(0.3)
	await _shot(HITFX + "09_death_spread")
	await _wait(1.2)
	get_tree().quit()


# ---------- 择境门 / 木兰草原演示（-- --meadow-shot） ----------

const MEADOW := "meadow_"


func _meadow_shot(tag: String) -> void:
	if DisplayServer.get_name() != "headless":
		await _shot(MEADOW + tag)


func _meadow_print(tag: String) -> void:
	print("[meadow-shot] %s：%s" % [tag, level.stats_text().replace("\n", " | ")])


## 飞 sec 秒：前进（可开疾遁），按前方地面高度调镜头俯仰保持离地 alt 米（贴地高速飞是流式加载最吃力的情形）；
## 返回 [最低前方覆盖率, 脚下不是 LOD0 的帧数, 总帧数]
func _meadow_cruise(sec: float, alt: float, boost: bool, print_every := 1.0) -> Array:
	Input.action_press("move_forward")
	if boost:
		_shift(true)
	var t := 0.0
	var next := print_every
	var min_ahead := 1.0
	var bad := 0
	var frames := 0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
		frames += 1
		var p := player.global_position
		var v := player.velocity
		var ahead := p + Vector3(v.x, 0.0, v.z) * 1.2
		var g := maxf(level.terrain.height_at(p.x, p.z), level.terrain.height_at(ahead.x, ahead.z))
		cam.pitch = CameraRig.PITCH_DEFAULT + clampf((g + alt - p.y) * 0.012, -0.45, 0.6)
		var s: Variant = level.terrain.stats()
		if t > 1.0:
			min_ahead = minf(min_ahead, float(s["ahead"]))
		if int(s["under"]) != 0 and p.y - g < 60.0:
			bad += 1
		if t >= next:
			next += print_every
			_meadow_print("%.0fs 离地 %.0fm" % [t, p.y - level.terrain.height_at(p.x, p.z)])
	if boost:
		_shift(false)
	Input.action_release("move_forward")
	cam.pitch = CameraRig.PITCH_DEFAULT
	return [min_ahead, bad, frames]


func _run_meadow_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	# 1. 大厅里的择境门（门心里是草原）
	player.global_position = hall_portal.front(14.0) + Vector3(0, 0.1, 0)
	cam.snap(PI * 0.5 + 0.3, -0.1, 6.5)
	await _wait(2.5)
	await _meadow_shot("00_hall_portal")
	cam.snap(PI * 0.5, -0.06, 4.0)
	await _wait(0.5)
	await _meadow_shot("00b_hall_portal_close")
	# 2. 走进门 → 择境
	cam.snap(PI * 0.5, -0.12, 6.5)
	Input.action_press("move_forward")
	var opened: bool = await _wait_until(func() -> bool: return level_ui.is_open(), 8.0)
	Input.action_release("move_forward")
	print("[meadow-shot] 走进择境门弹出选关=%s 暂停=%s" % [opened, get_tree().paused])
	await _wait(0.3)
	await _meadow_shot("01_select")
	level_ui.pick(0, true)
	var t0 := Time.get_ticks_msec()
	var entered: bool = await _wait_until(func() -> bool: return level != null and not _switching, 25.0)
	print("[meadow-shot] 进入木兰草原=%s 用时 %dms 出生点 %s" % [entered, Time.get_ticks_msec() - t0, player.global_position])
	if not entered:
		get_tree().quit()
		return
	# 3. 出生点：正对远山 / 回头看回程门和石碑 / 草地近景
	await _wait(1.0)
	_meadow_print("出生点")
	await _meadow_shot("02_spawn")
	var yaw: float = level.spawn_yaw()
	cam.snap(yaw + PI * 0.8, -0.16, 10.0)
	await _wait(0.6)
	await _meadow_shot("03_exit_portal")
	cam.snap(yaw + 0.7, -0.04, 3.0)
	await _wait(0.4)
	await _meadow_shot("04_grass_close")
	# 4. 炼气走上坡：贴地、踩草
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, 6.5)
	Input.action_press("move_forward")
	await _wait(5.0)
	Input.action_release("move_forward")
	var p := player.global_position
	print("[meadow-shot] 走 5s：位置 %s 地面 %.2f 脚下差 %.2f 着地=%s" % [p, level.terrain.height_at(p.x, p.z),
			p.y - level.terrain.height_at(p.x, p.z), player.is_on_floor()])
	await _meadow_shot("05_walk")
	# 5. 筑基御风：低空巡航（升限按地面起算）
	player.set_realm(1, false)
	player.toggle_flight()
	await _wait(0.8)
	var r: Array = await _meadow_cruise(4.0, 18.0, false, 2.0)
	await _meadow_shot("06_zhuji_low")
	await _side_shot(MEADOW + "06b_zhuji_low_side", 1.1)
	# 6. 大乘：爬高俯瞰
	player.force_ground()
	player.global_position.y = level.terrain.height_at(player.global_position.x, player.global_position.z) + 0.1
	player.set_realm(7, false)
	await _wait(0.3)
	player.toggle_flight()
	await _wait(1.0)
	r = await _meadow_cruise(4.0, 420.0, false, 2.0)
	cam.pitch = -0.55
	await _wait(0.3)
	await _meadow_shot("07_high_view")
	cam.pitch = CameraRig.PITCH_DEFAULT
	# 7. 大乘疾遁：高空直飞 8 秒（约 315 m/s）
	level.worst_frame_ms = 0.0
	r = await _meadow_cruise(8.0, 300.0, true, 1.0)
	print("[meadow-shot] 高空疾遁 8s：前方覆盖最低 %.0f%%，最长帧 %.1fms，%d 帧" % [float(r[0]) * 100.0, level.worst_frame_ms, r[2]])
	await _meadow_shot("08_high_speed")
	# 8. 大乘疾遁：贴地 40 米高速飞 10 秒（流式加载最吃力）
	level.worst_frame_ms = 0.0
	r = await _meadow_cruise(10.0, 40.0, true, 1.0)
	print("[meadow-shot] 贴地疾遁 10s：前方覆盖最低 %.0f%%，脚下没 LOD0 的帧 %d/%d，最长帧 %.1fms" % [
			float(r[0]) * 100.0, r[1], r[2], level.worst_frame_ms])
	await _meadow_shot("09_low_speed")
	await _side_shot(MEADOW + "09b_low_speed_side", 1.0)
	# 9. 遁光落地（砸在坡上）
	cam.pitch = -1.1
	player.toggle_flight()
	var landed: bool = await _wait_until(func() -> bool: return player.st == Player.St.GROUND, 6.0)
	cam.pitch = CameraRig.PITCH_DEFAULT
	p = player.global_position
	print("[meadow-shot] 落地=%s 高度差 %.2f" % [landed, p.y - level.terrain.height_at(p.x, p.z)])
	await _wait(1.0)
	await _meadow_shot("10_landed")
	# 10. 回出生点，走进回程门回大厅
	player.set_realm(0, false)
	player.force_ground()
	var door: Node3D = level.exit_portal
	player.global_position = door.front(10.0) + Vector3.UP * 0.2
	var to := door.global_position - player.global_position
	cam.snap(atan2(-to.x, -to.z), CameraRig.PITCH_DEFAULT, 6.5)
	await _wait(1.5)
	await _meadow_shot("11_exit_portal_front")
	Input.action_press("move_forward")
	var back: bool = await _wait_until(func() -> bool: return level == null and not _switching, 15.0)
	Input.action_release("move_forward")
	print("[meadow-shot] 回大厅=%s 位置 %s 大厅可见=%s 敌人分组 %d" % [back, player.global_position, _hall_root.visible,
			get_tree().get_nodes_in_group("enemies").size()])
	await _wait(1.0)
	await _meadow_shot("12_back_in_hall")
	get_tree().quit()


# ---------- 空战斗法演示截图（-- --duel-shot） ----------

const DUEL := "duel_"


func _air_state() -> int:
	return int(player.air.state)


## 把主角摆到 e 的 +Z 方向 dist 米处（同高），侧视机位
func _duel_place(e: Node3D, dist: float, zoom := 7.0) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = e.global_position + Vector3(0.0, 0.0, dist)
	player.face_now(0.0)
	cam.snap(PI * 0.5, -0.06, zoom)


## 联机自检要一路跑完：主角气血一直补满
func _net_immortal() -> void:
	while level != null and level.raid != null and level.raid.running:
		player.melee.hp = 100.0
		await get_tree().process_frame


func _net_role() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--net="):
			return a.substr(6)
	return ""


## 联机自检：同一台机器上开三个实例，`-- --net=host`（房主，双人队）、`-- --net=mate`（双人队，应和房主同队）、
## `-- --net=foe`（独行，是敌人）。各自打印看到了什么、打没打得到，结果存 _shots/net_<角色>.txt。
func _run_net_demo(role: String) -> void:
	if role.begins_with("ally_"):
		# AI 道友的联机同步自检（`--net=ally_host` / `--net=ally_mate` 双开），见 ally_selftest.gd
		await (load("res://scripts/ally_selftest.gd") as GDScript).call("net", self, role)
		return
	if role.begins_with("camp_"):
		# 固定刷怪点的联机自检（`--net=camp_host` / `--net=camp_mate` 双开），见 camp_net_selftest.gd
		await (load("res://scripts/camp_net_selftest.gd") as GDScript).call("run", self, role)
		return
	var out: Array = []
	var say := func(s: String) -> void:
		print("[net:%s] %s" % [role, s])
		out.append(s)
	await _wait(1.0)
	if role == "ui":
		# 只看画面：大厅里的择境门（门心预览）和入图界面
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
		var front := hall_portal.front(9.0)
		player.global_position = front + Vector3(0, 0.1, 0)
		var to := hall_portal.center() - player.global_position
		cam.snap(atan2(-to.x, -to.z), -0.05, 5.0)
		await _wait(3.5)
		await _shot("net_ui_portal")
		level_ui.open()
		await get_tree().process_frame
		level_ui.pick(0)
		for i in 40:
			await get_tree().process_frame
		await _shot("net_ui_modes")
		get_tree().quit()
		return
	player.set_realm(4, false)
	net.my_name = {"host": "房主甲", "mate": "队友乙", "foe": "敌人丙"}.get(role, role)
	level_ui.team_size = 1 if role == "foe" else 2
	if role == "host":
		level_ui.mode = "host"
	else:
		await _wait(6.0 if role == "mate" else 9.0)   # 等房主建好；敌人最后进，顺便测中途加入
		level_ui.mode = "join"
		level_ui.join_ip = "127.0.0.1"
	await _enter_level("meadow")
	if level == null:
		say.call("没进去（加入失败）")
		get_tree().quit()
		return
	var rd = level.raid
	rd._mob_root.visible = true
	_net_immortal()
	say.call("进入大世界：联机=%s 我的编号 %d 房间 %d 人 种子 %d 亮着的传送阵 %s" % [net.active, net.my_id, net.players.size(), net.seed_v,
			str(rd._extracts.map(func(e: Dictionary) -> bool: return bool(e["active"])))])
	# 各自站开一点，免得叠在一起
	var off: Vector3 = {"host": Vector3(0, 0, 0), "mate": Vector3(5, 0, 0), "foe": Vector3(-5, 0, 3)}.get(role, Vector3.ZERO)
	player.global_position = level.spawn_point() + off
	var t_end := Time.get_ticks_msec() + 60000
	var hp_min := 100.0
	var seen_mobs := 0
	var ids := {}      # 角色名 → 玩家编号
	# 等三个人到齐
	while Time.get_ticks_msec() < t_end and (net.players.size() < 3 or net.remotes.size() < 2):
		await _wait(0.5)
	if net.players.size() < 3:
		say.call("没等到三个人到齐（房间 %d 人）" % net.players.size())
	else:
		for id: int in net.players.keys():
			var nm: String = net.players[id]["name"]
			ids["host" if nm == "房主甲" else ("mate" if nm == "队友乙" else "foe")] = id
		await _wait(1.5)
		# 1. 谁是队友、谁能打、索敌选谁
		for id: int in net.remotes.keys():
			var r: Node3D = net.remotes[id]
			var res: int = r.air_hit(player, {"dmg": 38.0, "dir": Vector3.FORWARD, "kb": 3.0})
			say.call("看到 %s：队友=%s 在索敌分组里=%s 打他一下返回 %d（-1 = 打不到）" % [r.display_name, r.mate, r.is_in_group("air_foes"), res])
		if role == "host":
			var mid := Vector3.ZERO
			for id2: int in net.remotes.keys():
				mid += (net.remotes[id2] as Node3D).global_position
			mid /= float(net.remotes.size())
			var tv := mid - player.global_position
			cam.snap(atan2(-tv.x, -tv.z), -0.12, 9.0)
			await _wait(0.6)
			await _shot("net_host_view")
		# 2. 共享掉落：房主在队友脚边丢一件，队友走上去应该自动拾走，三边地上都没了
		await _wait(1.0)
		var bag0: int = rd.bag.size()
		if role == "host":
			var mp2: Vector3 = (net.remotes[ids["mate"]] as Node3D).global_position
			rd._drop_item(mp2 + Vector3(0.0, 0.3, 0.0), RaidData.make_gear(2, RandomNumberGenerator.new()), 0.3)
		await _wait(0.6)
		var drops_mid: int = rd._drops.size()
		await _wait(2.0)
		say.call("共享掉落：丢下后我这边地上 %d 件 → 2 秒后 %d 件；我的背包 %d -> %d" % [drops_mid, rd._drops.size(), bag0, rd.bag.size()])
		# 3. 雷劫旁观：队友渡一场（自动点），另外两人应该在他头上看到劫云
		if role == "mate":
			player.set_realm(1, false)
			rd.gm_tribulation(2)
			await _wait_until(func() -> bool: return rd.trib_active(), 3.0)
			if rd.trib_active():
				rd._trib.demo_auto = 1.0
		else:
			await _wait(2.5)
			say.call("旁观雷劫：我这边有 %d 场别人的雷劫在播，对方状态位 %d（4 = 渡劫中）" % [rd._spec.size(), int(net.remotes[ids["mate"]].flags)])
			if role == "host":
				var tv2: Vector3 = (net.remotes[ids["mate"]] as Node3D).global_position - player.global_position
				cam.snap(atan2(-tv2.x, -tv2.z), 0.25, 12.0)
				await _wait(1.5)
				await _shot("net_host_trib")
		# 4. 玩家之间的飞剑对波：敌人朝房主连发 → 房主收到预警 → 点「剑」接波 → 两边都进相持 → 房主连点获胜
		if role != "mate":
			rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED   # 这一步把自己名下的怪定住，免得被打断
			await _wait(1.0)
			player.force_ground()
			player.melee.hp = 100.0
			# 两人挪到远处单独对上（离别的怪和人远一点，索敌才会选中对方）
			var spot := Vector3(300.0, 0.0, 10.0 if role == "host" else -10.0)
			spot.y = level.ground(spot.x, spot.z) + 0.1
			player.global_position = spot
			await level.prewarm(4.0)
			await _wait(0.4)
			player.take_air()
			await _wait(1.2)
			player.mp = player.mp_max()
			var other: Node3D = net.remotes[ids["foe" if role == "host" else "host"]]
			var air := player.air
			air.target = other
			if role == "foe":
				await _wait(3.0)      # 等房主那边也升空站好
				Input.action_press("air_shot")
				await _wait_until(func() -> bool: return player.caster.channeling, 4.0)
				await _wait(0.4)
				var tg2: Variant = player.caster.aim_target()
				say.call("我在连发飞剑=%s（空战=%s），瞄着 %s" % [player.caster.channeling, player.st == Player.St.AIR,
						str(tg2.get("display_name")) if tg2 != null else "无"])
				await _wait_until(func() -> bool: return air.in_clash(), 5.0)
				say.call("被房主接波后我也进了对波=%s 我做主=%s" % [air.in_clash(), air._clash_auth])
				var hp1: float = player.melee.hp
				await _wait_until(func() -> bool: return not air.in_clash(), 10.0)
				Input.action_release("air_shot")
				await _wait(0.3)
				say.call("对波结束：我的状态 %s 气血 %d -> %d" % [air.state_name(), int(hp1), int(player.melee.hp)])
			else:
				var warned: bool = await _wait_until(func() -> bool: return air.warn_k() > 0.0, 9.0)
				say.call("收到对波预警=%s（我在空战=%s）对方在连发=%s 飞剑画面已收到 %d 柄" % [warned, player.st == Player.St.AIR, other.is_volleying(),
						int(net.stat["proj"])])
				air.demo_mash = 7.0
				air.press_shot()
				await _wait(0.6)
				say.call("接波后进了对波=%s 我做主=%s 交汇点 %.2f" % [air.in_clash(), air._clash_auth, air.clash_u()])
				cam.snap(PI * 0.5, -0.05, 14.0)
				await _wait(0.5)
				await _shot("net_host_clash")
				await _wait_until(func() -> bool: return not air.in_clash(), 10.0)
				air.demo_mash = 0.0
				say.call("对波结束：我的状态 %s" % air.state_name())
		else:
			await _wait_until(func() -> bool: return not rd._in_trib, 30.0)
			say.call("雷劫结束：境界 %s" % player.realm["name"])
		await _wait(2.0)
	hp_min = minf(hp_min, player.melee.hp)
	seen_mobs = maxi(seen_mobs, rd._puppets.size())
	say.call("结束：房间 %d 人 本队 %d 人 眼前别人的怪 %d 只 自己名下 %d 只；收到别人的飞剑画面 %d 柄、打击特效 %d 次、被别人的怪打中 %d 次" % [net.players.size(),
			net.team_count(), seen_mobs, rd._mobs.size(), int(net.stat["proj"]), int(net.stat["fx"]), int(net.stat["mobhit"])])
	var f := FileAccess.open("res://_shots/net_%s.txt" % role, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(out))
		f.close()
	# 2026-11-20：房主走真实的关窗口流程（net.gd 先发关房通知再退）——还在禁地里的人应当照撤离成功结算（raid_manager.room_collapsed）
	if role == "host":
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		await _wait(3.0)
	get_tree().quit()


## `-- --duel-shot --trib`：在大厅里把各段位的雷劫各渡一遍（自动点击，命中率 85%；最后一场故意全不点看失败），截图 duel_t*
func _run_trib_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	for item: Array in [[1, 0.9], [3, 0.9], [5, 0.9], [7, 0.9], [4, 0.0]]:
		var r: int = item[0]
		player.set_realm(r - 1, false)
		player.force_ground()
		_home()
		player.melee.hp = 100.0
		await _wait(0.4)
		var tb := Tribulation.new()
		tb.player = player
		tb.cam = cam
		tb.realm_to = r
		tb.demo_auto = item[1]
		var res := [false, 0, 0, false]
		tb.finished.connect(func(ok: bool, perfect: int, total: int) -> void:
			res[0] = ok
			res[1] = perfect
			res[2] = total
			res[3] = true
			if ok:
				player.set_realm(r))
		add_child(tb)
		var tref: WeakRef = weakref(tb)
		var tag := "t%d%s" % [r, "" if float(item[1]) > 0.0 else "_fail"]
		await _wait(1.3)
		await _shot(DUEL + "%s_intro" % tag)
		await _wait(2.4)
		await _shot(DUEL + "%s_play" % tag)
		if float(item[1]) > 0.0:
			# 等一道雷被挡下的那一瞬间再拍一张
			var d0: int = tb._done
			await _wait_until(func() -> bool: return tref.get_ref() == null or tref.get_ref()._done > d0 + 1, 4.0)
			await _shot(DUEL + "%s_block" % tag)
		await _wait_until(func() -> bool: return bool(res[3]), 20.0)
		await _wait(0.5)
		await _shot(DUEL + "%s_result" % tag)
		await _wait_until(func() -> bool: return tref.get_ref() == null, 6.0)
		print("[trib] 渡 %s（突破到 %s期）：%s 完美 %d / %d 气血 %d 结束后境界 %s 主角恢复处理=%s 镜头交还=%s" % [Tribulation.NAMES[r], Realm.LIST[r]["name"],
				"成功" if res[0] else "失败", res[1], res[2], int(player.melee.hp), player.realm["name"],
				player.process_mode == Node.PROCESS_MODE_INHERIT, cam.cine_k <= 0.001])
		await _wait(0.8)
	get_tree().quit()


## `-- --duel-shot --flair`：只跑「地面按攻击直接升空」和各境界的连段表现（结丹 → 大乘各打一套五连），截图 duel_f*
func _run_flair_demo() -> void:
	var AM := Player.AirMelee
	var air := player.air
	cam.lock_turn = false
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	# 筑基：地面按攻击仍是老的地面近战，不升空
	player.set_realm(1, false)
	_home()
	await _wait(0.3)
	player.melee.press_attack()
	await _wait(0.3)
	print("[flair] 筑基在地面按攻击：状态 %s（应仍在地面）" % ("空战" if player.st == Player.St.AIR else "地面"))
	await _wait(1.0)
	for realm_i: int in [2, 4, 5, 6, 7]:
		player.set_realm(realm_i, false)
		player.force_ground()
		_home()
		sandbag.demo_reset(player.global_position + Vector3(0.0, 2.2, -7.0))
		sandbag.hp_max = 99999.0
		sandbag.hp = 99999.0
		player.face_now(0.0)
		cam.snap(PI * 0.5, -0.06, 8.0)
		await _wait(0.5)
		# 地面上直接按攻击：应当腾空进入空战并开打
		var ev := InputEventAction.new()
		ev.action = "attack"
		ev.pressed = true
		Input.parse_input_event(ev)
		await _wait(0.12)
		var ev2 := InputEventAction.new()
		ev2.action = "attack"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		var entered := player.st == Player.St.AIR
		var y_in := player.global_position.y
		air.target = sandbag
		air._engage = 99.0
		var hp0: float = sandbag.hp
		var tag := "f%d" % realm_i
		for i in 5:
			air.press_attack()
			await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 3.0)
			await _wait(0.02)
			if i == 2 or i == 3:
				await _shot(DUEL + "%s_combo_%d" % [tag, i + 1])
			if i < 4:
				await _wait(0.12)
		await _shot(DUEL + "%s_finish" % tag)
		if realm_i == 4:
			# 空间破碎冲击帧：手动拉满拍一张看效果本身
			cam.impact_k = 1.0
			await _shot(DUEL + "f_shatter")
			cam.impact_k = 0.45
			await _shot(DUEL + "f_shatter_half")
			# 「诀」一个键按顺序轮放三式；长按「御」转聚气
			await _wait(1.5)
			player.mp = player.mp_max()
			for k in 3:
				air.cds[k] = 0.0
			var seq: Array = []
			for k in 4:
				seq.append(air.skill_name(air.next_skill()))
				air.press_art()
				await _wait(1.4)
			print("[flair] 「诀」连按四次放出的顺序：%s" % " → ".join(seq))
			player.threat.clear()
			player.mp = 20.0
			air.press_guard()
			await _wait(0.4)
			var st_a: String = air.state_name()
			await _wait(1.0)
			await _shot(DUEL + "f_buttons")
			print("[flair] 按住「御」0.4 秒：%s；1.4 秒：%s 灵力 20 -> %d" % [st_a, air.state_name(), int(player.mp)])
			air.release_guard()
			await _wait(0.3)
		await _wait(0.5)
		await _shot(DUEL + "%s_after" % tag)
		print("[flair] %s期（档位 %d）：地面按攻击升空=%s 五连打掉木人 %d 血 连击数 %d 木人被击飞=%s 主角仍在空战=%s 高度 %.1f -> %.1f" % [player.realm["name"], air.flair(), entered,
				int(hp0 - sandbag.hp), air.combo, sandbag.is_launched(), player.st == Player.St.AIR, y_in, player.global_position.y])
		await _wait(1.6)
	get_tree().quit()


## 瞬身追击一整轮（自检用）：按一下追上去截停，再点两下空中连击，最后一下终结重击；返回终结重击打没打中
func _duel_air_combo() -> bool:
	var air := player.air
	for id: String in AirMoves.JUGGLE:
		air.press_attack()
		await _wait_until(func() -> bool: return air.move_id == id and air._hit_done, 1.5)
		await _wait(0.03)
	air.press_attack()
	var ok: bool = await _wait_until(func() -> bool: return _air_state() == Player.AirMelee.A.SMASH and air._hit_done, 1.5)
	return ok and not air._whiff


## 高速格斗自检用：主角满状态、清掉连段计数，摆到 e 的 +Z 方向 dist 米处并锁定它
func _spark_setup(e: AirFoe, dist: float, zoom := 7.0) -> void:
	var air := player.air
	player.melee.hp = 100.0
	player.mp = player.mp_max()
	air.burst = AirMoves.BURST_MAX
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


## `-- --duel-shot --spark [--touch]`：高速格斗这一层（air_moves.gd 的招式表和攻防规则）的自检，逐项打印 [spark]、截图 duel_sp_*：
##   1 轻 → 轻 → 方向派生挑月 → 瞬身追击 → 空中连击三下 → 终结重击（连追三轮，最后一轮砸地）
##   2 护体：轻击被挡、削护体值 → 绕身击从背后打进去 → 蓄力重击破防 → 破防硬直里五连全中
##   3 御风突进（速度 / 到位）、途中按攻击出冲刺攻击、摇杆横推走弧线
##   4 瞬身：按早了不算、窗口里按 = 闪到背后 → 瞬身反击；对手背后贴着墙时落点换到侧面（合法性检查）
##   5 主角护体吃蓄力重击被破防；挨打硬直中挣脱；对手挣脱 / 受身 / 浮空第四下自动脱身
##   6 一个按规则出手的「假玩家」和真人陪练对打 40 秒：双方用过的招、打出的伤害、最长连续被控时间
func _run_spark_demo() -> void:
	var AM := Player.AirMelee
	var air := player.air
	cam.lock_turn = false
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	player.set_realm(2, false)    # 结丹：没有高境界的瞬步 / 分身花样，看得清基础招式
	_home()
	await _wait(0.2)
	player.take_air()
	await _wait(0.8)
	var sb_home := Vector3(-9.0, 18.0, -13.0)
	sandbag.hp_max = 99999.0
	if OS.get_cmdline_user_args().has("--spark-dead"):
		await _spark_dead()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-clash"):
		await _spark_clash()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-moves"):
		await _spark_moves()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-aura"):
		await _spark_aura()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-otg"):
		await _spark_otg()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-perf"):
		await _spark_perf()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-tiers"):
		await _spark_tiers()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-cam"):
		# 打斗镜头 / 护体受击的新旧对照（换位按住、平稳回正、护体滑退），流程和指标在 fight_cam_selftest.gd
		await (load("res://scripts/fight_cam_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--pve-hit"):
		# 2026-11-30 打野怪的受击反馈 / 伤害飘字分档 / 死亡收尾，流程和指标在 pve_hit_selftest.gd
		await (load("res://scripts/pve_hit_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-clip"):
		# 近战穿模（打怪 / 打首领时主角的身体陷进怪模型多深），流程和指标在 melee_clip_selftest.gd
		await (load("res://scripts/melee_clip_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--flair-tier"):
		# 2026-12-07 镇岳花样档按境界走（炼虚缩地 / 绕背瞬步 / 分身 / 乱舞），流程和指标在 flair_tier_selftest.gd
		await (load("res://scripts/flair_tier_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-feat"):
		# 远处长按蓄力飞过去 / 对拳空间裂缝 / 飞剑打走 / 对波中途别的操作的镜头，流程和指标在 fight_feat_selftest.gd
		await (load("res://scripts/fight_feat_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-idle"):
		await _spark_idle(foe, 20.0, 9.0)
		await _spark_idle(rival, 28.0, 9.0)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-home"):
		await _spark_homing(sb_home)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-ai"):
		# 只跑对打（调 AI 用）
		await _spark_duel(rival, 40.0, "16_duel")
		await _wait(1.0)
		await _spark_duel(foe, 25.0, "17_duel_easy")
		get_tree().quit()
		return

	# ---- 1. 轻 → 轻 → 挑月 → 瞬身追击 → 空中连击 → 终结重击 ----
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 5.0, 6.5)
	await _wait(0.4)
	var hp0: float = sandbag.hp
	for i in 2:
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		await _wait(0.03)
	Input.action_press("move_forward")
	air.press_attack()
	var lift: bool = await _wait_until(func() -> bool: return air.move_id == "d_up" and air._hit_done, 2.0)
	Input.action_release("move_forward")
	await _wait(0.04)
	await _shot(DUEL + "sp_01_lift")
	print("[spark] 轻 → 轻 → 前 + 攻：出招「%s」命中=%s 木人被打飞=%s 速度 %s" % [air.state_name(), lift, sandbag.is_launched(), sandbag.velocity()])
	for rnd in 3:
		var mp0 := player.mp
		var d0 := player.center().distance_to(sandbag.center())
		air.press_attack()      # 瞬身追击：截停
		var j1: bool = await _wait_until(func() -> bool: return air.move_id == "j1" and air._hit_done, 1.5)
		j1 = j1 and not air._whiff
		var jug: bool = sandbag.is_juggled()
		if rnd == 0:
			await _shot(DUEL + "sp_02_chase")
		await _wait(0.03)
		air.press_attack()
		var j2: bool = await _wait_until(func() -> bool: return air.move_id == "j2" and air._hit_done, 1.5)
		j2 = j2 and not air._whiff
		await _wait(0.03)
		air.press_attack()
		var j3: bool = await _wait_until(func() -> bool: return air.move_id == "j3" and air._hit_done, 1.5)
		j3 = j3 and not air._whiff
		if rnd == 0:
			await _shot(DUEL + "sp_03_juggle")
		await _wait(0.03)
		air.press_attack()      # 终结重击
		var fin: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 1.5)
		fin = fin and not air._whiff
		await _wait(0.03)
		if rnd == 0:
			await _shot(DUEL + "sp_04_finisher")
		print("[spark] 追击 %d：瞬移前相距 %.1fm，截停=%s 浮空=%s 空中连击 %s/%s 终结「%s」命中=%s 又打飞=%s 灵力 %d -> %d 追击计次 %d 连段伤害倍率 %.2f" % [
				rnd + 1, d0, j1, jug, j2, j3, air.state_name(), fin, sandbag.is_launched() and not sandbag.is_juggled(), int(mp0), int(player.mp),
				air._chase_n, AirMoves.dmg_scale(air._string_n)])
		await _wait(0.1)
	var crashed: bool = await _wait_until(func() -> bool: return sandbag.state == AirFoe.S.DOWN, 3.0)
	await _wait(0.05)
	await _shot(DUEL + "sp_05_crash")
	print("[spark] 三轮追击后：砸地=%s 还能再追=%s 拳脚命中 %d 下 连击数 %d 总伤害 %d" % [crashed, air.chase_ready(), air._string_n, air.combo, int(hp0 - sandbag.hp)])
	await _wait(2.6)

	# ---- 2. 护体 / 绕身击 / 破防 ----
	foe.hp_max = 99999.0
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -5.0))
	_spark_setup(foe, 5.0, 6.5)
	await _wait(0.6)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe.rig.play("f_guard")
	var fhp: float = foe.hp
	for i in 2:
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		await _wait(0.03)
	print("[spark] 轻击两下打护体：对手掉血 %d（应为 0）护体值 %.1f / %.1f" % [int(fhp - foe.hp), foe.guard_hp, AirMoves.GUARD_MAX])
	Input.action_press("move_right")
	air.press_attack()
	var fl: bool = await _wait_until(func() -> bool: return air.move_id == "d_fl" and air._hit_done, 2.0)
	Input.action_release("move_right")
	var f_fwd := Basis(Vector3.UP, foe._facing) * Vector3.FORWARD
	var behind := f_fwd.dot((player.center() - foe.center()).normalized())
	await _wait(0.03)
	await _shot(DUEL + "sp_06_flank")
	print("[spark] 左右 + 攻：出招「%s」命中=%s 对手掉血 %d 状态 %s 主角在它身后=%s（朝向点积 %.2f）" % [air.state_name(), fl, int(fhp - foe.hp),
			foe.state_name(), behind < 0.0, behind])
	await _wait(1.6)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -5.0))
	_spark_setup(foe, 5.0, 6.5)
	await _wait(0.6)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe.rig.play("f_guard")
	fhp = foe.hp
	air.demo_heavy("fwd", 0.5)
	var brk: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 2.5)
	await _wait(0.04)
	await _shot(DUEL + "sp_07_guard_break")
	print("[spark] 蓄力过半的重击打护体：命中=%s 对手状态 %s（应为破防、不被打飞=%s）掉血 %d 护体值 %.1f" % [brk, foe.state_name(), not foe.is_launched(),
			int(fhp - foe.hp), foe.guard_hp])
	await _wait(0.6)
	var landed := 0
	for i in 5:
		fhp = foe.hp
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		if foe.hp < fhp:
			landed += 1
		await _wait(0.03)
	print("[spark] 破防之后五连：命中 %d / 5 对手被打飞=%s" % [landed, foe.is_launched()])
	await _wait(2.5)

	# ---- 3. 御风突进 / 冲刺攻击 / 弧线切入 ----
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 45.0, 12.0)
	await _wait(0.4)
	var mp_d := player.mp
	air.demo_dash = true
	await _wait_until(func() -> bool: return _air_state() == AM.A.DASH, 1.0)
	await _wait(0.3)
	var v_dash := player.velocity.length()
	await _shot(DUEL + "sp_08_dash")
	var t_d := Time.get_ticks_msec()
	var arrived: bool = await _wait_until(func() -> bool: return _air_state() != AM.A.DASH, 2.5)
	air.demo_dash = false
	print("[spark] 御风突进 45m：速度 %.0f m/s，到位=%s（%s）离木人 %.1fm 用时约 %.2fs 耗灵力 %d" % [v_dash, arrived, "收住" if _air_state() == AM.A.IDLE else air.state_name(),
			player.center().distance_to(sandbag.center()), 0.3 + float(Time.get_ticks_msec() - t_d) * 0.001, int(mp_d - player.mp)])
	await _wait(0.8)
	_spark_setup(sandbag, 40.0, 12.0)
	await _wait(0.3)
	hp0 = sandbag.hp
	air.demo_dash = true
	await _wait_until(func() -> bool: return _air_state() == AM.A.DASH, 1.0)
	await _wait(0.15)
	air.press_attack()
	air.demo_dash = false
	var dk: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.move_id == "dash" and air._hit_done, 2.5)
	await _wait(0.03)
	await _shot(DUEL + "sp_09_dash_attack")
	print("[spark] 突进途中按攻击：冲刺攻击「%s」命中=%s 木人掉血 %d" % [air.state_name(), dk, int(hp0 - sandbag.hp)])
	await _wait(1.2)
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 40.0, 14.0)
	await _wait(0.3)
	var from_dir := (sandbag.center() - player.center()).normalized()
	var side_max := 0.0
	var p0 := player.center()
	Input.action_press("move_right")
	air.demo_dash = true
	await _wait_until(func() -> bool: return _air_state() == AM.A.DASH, 1.0)
	while _air_state() == AM.A.DASH:
		var rel := player.center() - p0
		side_max = maxf(side_max, (rel - from_dir * rel.dot(from_dir)).length())
		await get_tree().process_frame
	air.demo_dash = false
	Input.action_release("move_right")
	var to_dir := (sandbag.center() - player.center()).normalized()
	print("[spark] 突进时摇杆横推：最大偏出直线 %.1fm，到位时绕过了 %d°，离木人 %.1fm" % [side_max, int(rad_to_deg(from_dir.angle_to(to_dir))),
			player.center().distance_to(sandbag.center())])
	await _wait(0.8)

	await _spark_homing(sb_home)

	# ---- 4. 瞬身 / 瞬身反击 / 落点合法性 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	await _wait(0.6)
	foe.force_attack(false)
	await _wait(0.08)
	var tth := foe.time_to_hit()
	var early: bool = air.try_vanish_press()
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.18, 2.0)
	var cue: bool = air.vanish_cue()
	var mp_v := player.mp
	var van: bool = air.try_vanish_press()
	var f_fwd2 := Basis(Vector3.UP, foe._facing) * Vector3.FORWARD
	var behind2 := f_fwd2.dot((player.center() - foe.center()).normalized())
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_10_vanish")
	print("[spark] 瞬身：离判定 %.2fs 时按 = %s（应为 false）；窗口里（提示=%s）按 = %s，闪到背后=%s 对手状态 %s 灵力 %d -> %d 可反击=%s 下一次窗口 %.3fs" % [tth, early,
			cue, van, behind2 < 0.0, foe.state_name(), int(mp_v), int(player.mp), air.counter_ready(), AirMoves.vanish_window(air._vanish_count())])
	air.press_attack()
	var ctr: bool = await _wait_until(func() -> bool: return air.move_id == "ctr" and air._hit_done, 2.0)
	await _shot(DUEL + "sp_11_counter")
	print("[spark] 瞬身反击：命中=%s 对手被打飞=%s" % [ctr, foe.is_launched()])
	await _wait(2.2)
	# 对手背后紧贴一堵墙：瞬身的落点不能在墙里 / 墙后
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	var wall := StaticBody3D.new()
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(8.0, 8.0, 1.0)
	wcs.shape = wbox
	wall.add_child(wcs)
	var wmi := MeshInstance3D.new()
	var wmesh := BoxMesh.new()
	wmesh.size = wbox.size
	wmi.mesh = wmesh
	wall.add_child(wmi)
	_hall_root.add_child(wall)
	wall.global_position = foe.center() + Vector3(0.0, 0.0, -1.3)
	await _wait(0.6)
	var want_spot := foe.center() + Vector3(0.0, -1.05, -1.7)
	var legal_raw: bool = air._legal(want_spot, foe.center())
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.18, 2.0)
	var van2: bool = air.try_vanish_press()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_12_vanish_wall")
	var pz := player.global_position.z - foe.global_position.z
	print("[spark] 对手背后贴墙：背后那个落点合法=%s（应为 false）；瞬身=%s 实际落点相对对手 (%.1f, %.1f, %.1f) 没进墙=%s" % [legal_raw, van2,
			player.global_position.x - foe.global_position.x, player.global_position.y - foe.global_position.y, pz, pz > -0.8 + 0.3])
	var low: Vector3 = air.safe_spot(Vector3(30.0, 0.6, 30.0), Vector3(30.0, -3.0, 32.0))
	var edge: Vector3 = air.safe_spot(Vector3(player.bound - 0.5, 12.0, 0.0), Vector3(player.bound + 2.0, 11.0, 0.0))
	print("[spark] 落点在地面以下 → 改到 y=%.2f（≥ 0.7）；落点出界 → 改到 x=%.1f（界 %.0f）" % [low.y, edge.x, player.bound])
	wall.queue_free()
	await _wait(1.5)

	# ---- 5. 被破防 / 挣脱 / 对手的挣脱与受身 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	await _wait(0.6)
	foe.force_attack(true)
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.45, 2.5)
	air.press_guard()       # 离判定还有 0.45 秒：不在瞬身窗口里，只是普通护体
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE and foe._hit_done, 2.5)
	await _wait(0.04)
	await _shot(DUEL + "sp_13_player_crush")
	print("[spark] 护体硬接红光重击：主角状态「%s」气血 %d" % [air.state_name(), int(player.melee.hp)])
	air.release_guard()
	await _wait(1.6)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	await _wait(0.6)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return _air_state() == AM.A.HURT, 2.5)
	var b0 := air.burst
	var can_b: bool = air.can_burst()
	air.press_guard()
	air.release_guard()
	await _wait(0.06)
	await _shot(DUEL + "sp_14_burst")
	print("[spark] 挨打硬直中按「御」：可挣脱=%s 罡气 %.1f -> %.1f 主角状态「%s」对手状态 %s 被震开到 %.1fm" % [can_b, b0, air.burst, air.state_name(),
			foe.state_name(), player.center().distance_to(foe.center())])
	await _wait(1.5)
	rival.hp_max = 99999.0
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	rival.ai_enabled = true
	rival._cd = 99.0
	rival._vanish_cd = 99.0
	rival._volley_cd = 99.0
	rival._shoot_cd = 99.0
	rival._dash_cd = 99.0
	await get_tree().process_frame      # 等它这一帧把水平定下来（那时会重掷挣脱的下数），再设成第 4 下挣脱
	rival._burst_at = 4
	rival.no_react = true   # 这几项是照剧本直接打它：让它不自己护体 / 瞬身，结果才是确定的（对打前再放开）
	_spark_setup(rival, 3.0, 6.0)
	await _wait(0.3)
	var rs: Array = []
	for i in 4:
		rs.append(rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 3.0, "stun": 0.5, "launch": "", "heavy": false}))
		await _wait(0.1)
	var r_after: int = rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 3.0, "stun": 0.5, "launch": "", "heavy": false})
	await _shot(DUEL + "sp_15_foe_burst")
	print("[spark] 对手连挨 4 下（设定第 4 下挣脱）：罡气 1 -> %.1f 主角状态「%s」随后再打返回 %d（-1 = 无敌中）" % [rival.burst, air.state_name(), r_after])
	await _wait(1.2)
	rival._cd = 99.0
	rival._burst_at = 99
	var t_l := Time.get_ticks_msec()
	rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.25, -1.0).normalized(), "kb": 40.0, "stun": 1.0, "launch": "fwd", "heavy": true})
	await _wait_until(func() -> bool: return rival.state != AirFoe.S.BLOWN, 3.0)
	print("[spark] 对手被打飞后受身：%.2fs 后稳住（表 %.2fs × 水平系数），状态 %s" % [float(Time.get_ticks_msec() - t_l) * 0.001, AirMoves.tech_time(1), rival.state_name()])
	await _wait(1.5)
	rival._cd = 99.0
	rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.25, -1.0).normalized(), "kb": 30.0, "stun": 1.0, "launch": "fwd", "heavy": true})
	await _wait(0.15)
	var js: Array = []
	for i in 4:
		rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 2.0, "stun": 0.6, "launch": "", "heavy": false})
		js.append(rival.state_name())
		await _wait(0.12)
	print("[spark] 对手浮空连挨 4 下：状态依次 %s（第 4 下应脱身）" % " → ".join(js))
	await _wait(1.5)

	# ---- 6. 假玩家分别和真人陪练、魔修对打 ----
	rival.no_react = false
	await _spark_duel(rival, 40.0, "16_duel")
	await _wait(1.0)
	foe.hp_max = 900.0
	await _spark_duel(foe, 25.0, "17_duel_easy")
	await _wait(0.5)
	get_tree().quit()


## 高速格斗自检 · 主角悬停不动、不还手：对手应该自己靠上来打（主动性）。打印它经历的状态、多久第一次打到主角、最后离多远
func _spark_idle(e: AirFoe, dist: float, secs: float) -> void:
	var air := player.air
	e.demo_reset(player.global_position + Vector3(0.0, 0.0, -dist))
	e.ai_enabled = true
	_spark_setup(e, dist, 10.0)
	e._cd = 0.5
	var seen := {}
	var first_hit := -1.0
	var tt := 0.0
	var d_min := dist
	while tt < secs:
		tt += get_process_delta_time()
		seen[e.state_name()] = true
		d_min = minf(d_min, player.center().distance_to(e.center()))
		if first_hit < 0.0 and player.melee.hp < 100.0:
			first_hit = tt
		if player.st != Player.St.AIR:
			player.take_air()
		await get_tree().process_frame
	print("[spark] 主角悬停不还手 %d 秒，「%s」从 %dm 外：经历 %s；第一次打到主角 %.1fs；最近到 %.1fm，最后相距 %.1fm；主角气血 %d 状态「%s」；它的状态机 %d 冷却 %.2f 灵力 %d" % [
			int(secs), e.display_name, int(dist), seen.keys(), first_hit, d_min, player.center().distance_to(e.center()), int(player.melee.hp),
			air.state_name(), int(e.state), e._cd, int(e.mp)])
	e.ai_enabled = false
	await _wait(1.0)


## `-- --duel-shot --zone [--touch]`：斗法台（spar_zone.gd）自检，打印 [zone]、截图 duel_zone_*：
##   从出生点望过去 → 走到台前（石碑、界线、石柱、悬着的陪练）→ 走到石碑前换档 → 腾空靠近开打（假玩家打 12 秒）
##   → 打赢升档 → 在台上陨落：送回出生点，陪练收手回满
func _run_zone_demo() -> void:
	var air := player.air
	var z := spar
	var c := SparZone.CENTER
	var d := SparZone.way()
	var yaw := atan2(-d.x, -d.z)
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	player.set_realm(2, false)
	# 1. 从出生点望过去
	_home()
	player.face_now(yaw)
	cam.snap(yaw, -0.02, 6.5)
	await _wait(0.6)
	await _shot(DUEL + "zone_01_from_spawn")
	print("[zone] 斗法台中心 %s 半径 %.0f，离出生点 %.0fm；陪练「%s」水平 %.2f 气血 %d 在 %s 状态 %s" % [c, SparZone.R, c.length(),
			z.partner.display_name, z.partner.skill, int(z.partner.hp_max), z.partner.global_position.snapped(Vector3.ONE * 0.1), z.partner.state_name()])
	# 2. 台前
	player.global_position = SparZone.entrance(24.0) + Vector3(0.0, 0.1, 0.0)
	cam.snap(yaw, -0.1, 10.0)
	await _wait(0.6)
	await _shot(DUEL + "zone_02_entrance")
	# 3. 走到石碑前换档
	var seen: Array = []
	for i: int in [2, 1]:
		player.global_position = z.stele_pos(i) - d * 1.6 + Vector3(0.0, 0.1, 0.0)
		await _wait(0.5)
		seen.append("%s（水平 %.2f 气血 %d）" % [z.partner.display_name, z.partner.skill, int(z.partner.hp_max)])
	cam.snap(yaw, -0.12, 7.0)
	await _wait(0.3)
	await _shot(DUEL + "zone_03_tier")
	print("[zone] 走到「高手」「进阶」碑前：%s；当前档 %d" % [" → ".join(seen), z.tier])
	# 4. 腾空靠近：陪练应当自己迎上来
	player.global_position = c + Vector3(0.0, 0.1, 26.0)
	await _wait(0.2)
	var idle_before: String = z.partner.state_name()
	player.take_air()
	await _wait(0.9)
	player.global_position = c + Vector3(0.0, SparZone.HOVER, 20.0)
	player.velocity = Vector3.ZERO
	var woke: bool = await _wait_until(func() -> bool: return z.partner.state != AirFoe.S.IDLE, 3.0)
	print("[zone] 人在地面时陪练「%s」；腾空到 20 米内它迎上来=%s" % [idle_before, woke])
	await _spark_duel(z.partner, 12.0, "zone_04_fight", false)
	z.partner.ai_enabled = true
	# 5. 打赢升档
	var t_was: int = z.tier
	z.partner.hp = 1.0
	z.partner.air_hit(player, {"dmg": 50.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 3.0, "stun": 0.5, "launch": "", "heavy": false, "burst": true})
	await _wait(0.3)
	var dead_now: bool = not z.partner.is_alive()
	await _wait_until(func() -> bool: return z.partner.is_alive(), 9.0)
	await _wait(0.4)
	await _shot(DUEL + "zone_05_next_tier")
	print("[zone] 打赢：陪练溃散=%s 胜场 %d 档位 %d -> %d，重新凝聚出来的是「%s」气血 %d/%d 离台心 %.1fm" % [dead_now, z.wins, t_was, z.tier,
			z.partner.display_name, int(z.partner.hp), int(z.partner.hp_max), z.partner.global_position.distance_to(c + Vector3(0.0, SparZone.HOVER, 0.0))])
	# 6. 在台上陨落：送回出生点，陪练收手回满
	if player.st != Player.St.AIR:
		player.take_air()
		await _wait(0.9)
	player.global_position = c + Vector3(0.0, SparZone.HOVER, 6.0)
	z.partner.hp = z.partner.hp_max * 0.5
	player.melee.hp = 3.0
	air._iframe = 0.0
	var r: int = air.receive_attack(z.partner, {"dmg": 10.0, "dir": Vector3(0.0, 0.0, 1.0), "heavy": true, "kb": 26.0, "contact": player.center()})
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "zone_06_dead")
	var st_dead: String = air.state_name()
	var back: bool = await _wait_until(func() -> bool: return not player.dead and player.st == Player.St.GROUND, 8.0)
	await _wait(1.2)
	await _shot(DUEL + "zone_07_respawn")
	print("[zone] 在台上陨落：返回 %d 状态「%s」；回到出生点=%s 位置 %s 气血 %d；陪练气血 %d/%d 状态 %s" % [r, st_dead, back,
			player.global_position.snapped(Vector3.ONE * 0.1), int(player.melee.hp), int(z.partner.hp), int(z.partner.hp_max), z.partner.state_name()])
	get_tree().quit()


## 高速格斗自检 · 飞剑对波（`-- --duel-shot --spark --spark-clash`）：和高手水平的陪练对三次 —— 不点 / 每秒点 5 下 / 每秒点 10 下，
## 打印交汇点随时间的位置、双方灵力、镜头换过哪些机位、谁赢，按机位截图 duel_sp_2x_clash_*（能量束、交汇光核、压制、终爆）
func _spark_clash() -> void:
	var air := player.air
	for mash: float in [0.0, 5.0, 10.0]:
		var tag := "sp_2%d_clash" % (0 if mash < 1.0 else (1 if mash < 7.0 else 2))
		rival.hp_max = 99999.0
		rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -26.0))
		rival.skill = 0.92
		rival.ai_enabled = true
		rival._cd = 99.0
		rival._shoot_cd = 99.0
		rival._dash_cd = 99.0
		rival._vanish_cd = 99.0
		_spark_setup(rival, 26.0, 12.0)
		air.demo_mash = mash
		await _wait(0.4)
		rival._start_volley(0.3)
		var t_w := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t_w < 350:
			await get_tree().process_frame
		air.press_shot()
		var began: bool = await _wait_until(func() -> bool: return air.in_clash(), 3.0)
		var hp0: float = player.melee.hp
		var rhp: float = rival.hp
		var mp0 := player.mp
		var rmp: float = rival.mp
		var track: Array = []
		var shots := {}
		var tt := 0.0
		var next := 0.0
		var u_last := 0.5
		while air.in_clash() and tt < 12.0:
			tt += get_process_delta_time()
			u_last = air.clash_u()
			if tt >= next:
				next += 0.6
				track.append("%.2f" % u_last)
			var sh: int = air._clash_shot
			if not shots.has(sh) and air._clash_shot_t > 0.35:
				shots[sh] = true
				await _shot(DUEL + "%s_cam%d" % [tag, sh])
			await get_tree().process_frame
		for i in 4:
			await get_tree().process_frame
		await _shot(DUEL + "%s_boom" % tag)
		await _wait(0.25)
		await _shot(DUEL + "%s_after" % tag)
		print("[spark] 对波（每秒点 %d 下，对手水平 %.2f）：进入=%s 用时 %.1fs 交汇点 %s → 结局 %s；主角灵力 %d -> %d 对手灵力 %d -> %d；镜头机位 %s；主角气血 %d -> %d 对手掉血 %d 被轰飞=%s" % [
				int(mash), rival.skill, began, tt, " ".join(track), "主角赢" if u_last > 0.5 else "主角输", int(mp0), int(player.mp), int(rmp), int(rival.mp),
				shots.keys(), int(hp0), int(player.melee.hp), int(rhp - rival.hp), rival.is_launched()])
		air.demo_mash = 0.0
		await _wait(2.6)
		if player.dead:
			await _wait_until(func() -> bool: return not player.dead, 6.0)
			await _wait(0.6)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(0.9)
	# 贴身、贴地时触发：应先把两个人拉开到安全距离、抬到离地够高，再开始相持
	rival.demo_reset(Vector3(8.0, 1.2, 60.0))
	rival.ai_enabled = true
	rival._cd = 99.0
	rival._volley_cd = 99.0
	rival._shoot_cd = 99.0
	rival._dash_cd = 99.0
	_spark_setup(rival, 3.0, 9.0)
	air.demo_mash = 6.0
	await _wait(0.4)
	var d_was := player.center().distance_to(rival.center())
	var y_was := player.global_position.y
	var mp_was := player.mp
	var ok_c: bool = air.start_clash(rival)
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_23_clash_close_a")
	var u_mid := air.clash_u()
	var mp_mid := player.mp
	await _wait(0.7)
	await _shot(DUEL + "sp_23_clash_close_b")
	print("[spark] 贴身贴地触发对波：进入=%s 两人相距 %.1fm -> %.1fm（安全距离 %.0f）主角离地 %.1fm -> %.1fm 对手离地 %.1fm（下限 %.1f）；拉开期间交汇点 %.2f 灵力 %d -> %d" % [
			ok_c, d_was, player.center().distance_to(rival.center()), air.CLASH_SAFE, y_was, player.global_position.y, rival.global_position.y,
			air.CLASH_ALT, u_mid, int(mp_was), int(mp_mid)])
	await _wait_until(func() -> bool: return not air.in_clash(), 10.0)
	air.demo_mash = 0.0
	rival.skill = 0.8


## 高速格斗自检 · 投技 / 拳劲对拼 / 瞬身剑诀（`-- --duel-shot --spark --spark-moves [--touch]`），截图 duel_sp_3x_*：
##   投技：对护体的对手 摇杆后拉 + 攻 → 擒住、抡、甩飞；紧接着再抓（刚被摔过）应该抓空；对正在出手的对手也抓不住
##   对手的擒拿：主角举着护体被擒住 → 不点被甩出去；连点四下挣开
##   拳劲对拼：两边同时出手自然触发一次；另外直接开两场，不点（输）和每秒点 9 下（赢）
##   瞬身剑诀：瞬身之后按「剑」→ 贴脸一轮飞剑把对手轰飞
func _spark_moves() -> void:
	var AM := Player.AirMelee
	var air := player.air
	foe.hp_max = 99999.0
	rival.hp_max = 99999.0
	# ---- 投技 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	_spark_setup(foe, 3.0, 7.0)
	await _wait(0.5)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe.rig.play("f_guard")
	var fhp: float = foe.hp
	Input.action_press("move_back")
	await get_tree().process_frame
	var ready: bool = air.throw_ready()
	air.press_attack()
	var st0: String = air.state_name()
	var held: bool = await _wait_until(func() -> bool: return foe.state == AirFoe.S.GRABBED, 1.5)
	await _wait(0.3)
	await _shot(DUEL + "sp_30_throw_spin")
	Input.action_release("move_back")
	var thrown: bool = await _wait_until(func() -> bool: return foe.state == AirFoe.S.BLOWN, 2.0)
	var v_t: float = foe.velocity().length()
	await _wait(0.06)
	await _shot(DUEL + "sp_31_throw_release")
	print("[spark] 投技（对护体的对手 后拉 + 攻）：按钮提示「擒」=%s 出招「%s」擒住=%s 甩飞=%s 速度 %.0f m/s 对手掉血 %d 可追击=%s" % [ready, st0, held, thrown, v_t,
			int(fhp - foe.hp), air.chase_ready()])
	air.press_attack()
	await _wait(0.12)
	print("[spark] 甩出去后再按「攻」：主角「%s」追击次数 %d 离对手 %.1fm" % [air.state_name(), air._chase_n, player.center().distance_to(foe.global_position)])
	await _wait(2.4)
	_spark_setup(foe, 3.0, 7.0)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe._ungrab = 3.0
	Input.action_press("move_back")
	await get_tree().process_frame
	air.press_attack()
	await _wait(0.35)
	var again: bool = foe.state == AirFoe.S.GRABBED
	Input.action_release("move_back")
	await _wait(1.0)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	_spark_setup(foe, 3.0, 7.0)
	await _wait(0.4)
	foe.force_attack(false)
	Input.action_press("move_back")
	await get_tree().process_frame
	air.press_attack()
	await _wait(0.35)
	var vs_atk: bool = foe.state == AirFoe.S.GRABBED
	Input.action_release("move_back")
	print("[spark] 刚被摔过再抓：擒住=%s（应为 false）；对正在出手的对手：擒住=%s（应为 false）主角状态「%s」" % [again, vs_atk, air.state_name()])
	await _wait(1.8)
	# ---- 对手的擒拿 ----
	for taps: int in [0, 4]:
		rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
		rival.ai_enabled = true
		rival._cd = 99.0
		rival._volley_cd = 99.0
		rival._shoot_cd = 99.0
		rival._dash_cd = 99.0
		rival._vanish_cd = 99.0
		_spark_setup(rival, 2.8, 7.0)
		await _wait(0.5)
		air.press_guard()
		await _wait(0.3)
		rival._begin_grab()
		var php: float = player.melee.hp
		var caught: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.GRABBED, 2.0)
		if taps == 0:
			await _wait(0.2)
			await _shot(DUEL + "sp_32_grabbed")
		for i in taps:
			await _wait(0.08)
			air.press_attack()
		await _wait_until(func() -> bool: return _air_state() != AM.A.GRABBED, 2.0)
		var st_g: String = air.state_name()
		air.release_guard()
		await _wait(0.3)
		print("[spark] 对手擒拿（主角举着护体）连点 %d 下：被擒=%s 之后主角「%s」气血 %d -> %d 对手状态 %s" % [taps, caught, st_g, int(php), int(player.melee.hp), rival.state_name()])
		await _wait(2.2)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(0.9)
	# ---- 拳劲对拼 ----
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
	rival.ai_enabled = true
	rival._cd = 99.0
	rival._vanish_cd = 99.0
	rival.no_react = true
	_spark_setup(rival, 2.8, 8.0)
	air._brawl_cd = 0.0
	await _wait(0.5)
	rival.force_attack(false)
	await _wait_until(func() -> bool: return rival.state == AirFoe.S.STRIKE, 2.0)
	air.press_attack()
	var nat: bool = await _wait_until(func() -> bool: return air.in_brawl(), 0.6)
	air.demo_mash = 9.0
	print("[spark] 两边同时出手：自然进入拳劲对拼=%s" % nat)
	if nat:
		# 2026-11-25 开场的时停：停住的半拍里截一张（空间波动 + 小光晕，两个人定着），放开的那一下再截一张
		await _wait(0.14)
		var frozen_mid: bool = air._brawl_intro and Combat.frozen()
		await _shot(DUEL + "sp_33_brawl_0a")
		var t_in := Time.get_ticks_msec()
		await _wait_until(func() -> bool: return not air._brawl_intro, 1.0)
		for i in 2:
			await get_tree().process_frame
		await _shot(DUEL + "sp_33_brawl_0b")
		print("[spark] 对拼开场时停：停住的半拍里还定着=%s，放开后出拳数 %d（截图时），时停设定 %.2fs" % [frozen_mid, air._brawl_n, Player.AirMelee.BRAWL_FREEZE])
		# 第一次换位：冲到一半截一张（残影、拖线、速度线），冲到位对撞那一下再截一张（空间波动、碎裂）
		var hops := [0]
		var was_mv := [false]
		var cnt := func() -> void:
			var mv: bool = air._brawl_mv >= 0.0
			if mv and not was_mv[0]:
				hops[0] = int(hops[0]) + 1
			was_mv[0] = mv
		get_tree().process_frame.connect(cnt)
		await _wait_until(func() -> bool: return air._brawl_mv >= 0.05, 1.5)
		var mid_c: Vector3 = air._brawl_c
		await _shot(DUEL + "sp_33_brawl_a")
		await _wait_until(func() -> bool: return air._brawl_mv < 0.0, 0.5)
		for i in 3:
			await get_tree().process_frame
		await _shot(DUEL + "sp_33_brawl_b")
		print("[spark] 对拼换位：冲刺全程 %.2fs 路程 %.1fm（合 %.0f m/s）；截图时冲到 %.1fm 处；空间扭曲强度 %.3f" % [Player.AirMelee.BRAWL_MOVE_T,
				air._brawl_from.distance_to(air._brawl_to), air._brawl_from.distance_to(air._brawl_to) / Player.AirMelee.BRAWL_MOVE_T,
				air._brawl_from.distance_to(mid_c), Vfx.warp_k])
		await _wait(0.25)
		await _shot(DUEL + "sp_33_brawl_c")
		await _wait_until(func() -> bool: return not air.in_brawl(), 5.0)
		get_tree().process_frame.disconnect(cnt)
		print("[spark] 这一场对拼一共换位 %d 次" % int(hops[0]))
		await _wait(0.1)
		await _shot(DUEL + "sp_34_brawl_end")
		print("[spark] 对拼（每秒点 9 下）：优势条 %.2f 对手被打飞=%s 可追击=%s" % [air.brawl_u(), rival.is_launched(), air.chase_ready()])
	air.demo_mash = 0.0
	await _wait(2.5)
	for mash: float in [0.0, 9.0]:
		rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
		rival.ai_enabled = true
		rival._cd = 99.0
		rival.no_react = true
		_spark_setup(rival, 2.8, 8.0)
		await _wait(0.4)
		air.demo_mash = mash
		var p0 := player.global_position
		air._start_brawl(rival)
		var far := 0.0
		var tb := 0.0
		while air.in_brawl() and tb < 6.0:
			tb += get_process_delta_time()
			far = maxf(far, player.global_position.distance_to(p0))
			await get_tree().process_frame
		await _wait(0.15)
		print("[spark] 直接开一场对拼（每秒点 %d 下）：用时 %.1fs 优势条 %.2f → %s；期间最远闪到 %.1fm 外；主角「%s」气血 %d 对手被打飞=%s" % [int(mash), tb, air.brawl_u(),
				"主角赢" if air.brawl_u() >= 0.5 else "主角输", far, air.state_name(), int(player.melee.hp), rival.is_launched()])
		air.demo_mash = 0.0
		await _wait(2.5)
		if player.dead:
			await _wait_until(func() -> bool: return not player.dead, 6.0)
			await _wait(0.6)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(0.9)
	rival.no_react = false
	# ---- 瞬身剑诀 ----（先把陪练请走，免得它在旁边插手）
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(34.0, 0.0, 34.0))
	await _wait(0.5)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 7.0)
	await _wait(0.6)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.18, 2.0)
	print("[spark] （瞬身剑诀前）主角 %s「%s」陨落=%s 灵力 %d 对手 %s 离判定 %.2fs 相距 %.1fm" % [player.state_text(), air.state_name(), player.dead, int(player.mp),
			foe.state_name(), foe.time_to_hit(), player.center().distance_to(foe.global_position)])
	var van: bool = air.try_vanish_press()
	var mp0 := player.mp
	fhp = foe.hp
	await get_tree().process_frame
	air.press_shot()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_35_counter_blast")
	await _wait(0.4)
	print("[spark] 瞬身=%s 之后按「剑」：对手被轰飞=%s 掉血 %d 灵力 %d -> %d" % [van, foe.is_launched(), int(fhp - foe.hp), int(mp0), int(player.mp)])
	await _wait(1.0)


## 自检用：把对手摆到主角前方 dist 米、离地 h 米，一记重手往下打，等它砸进地里。返回砸没砸实
func _otg_slam(e: AirFoe, dist: float, h: float) -> bool:
	var air := player.air
	e.demo_reset(player.global_position + Vector3(0.0, 0.0, -dist))
	_spark_setup(e, dist, 8.0)
	player.global_position.y = h
	e.global_position.y = h
	await _wait(0.4)
	air._launched = e
	e.air_hit(player, {"dmg": 6.0, "dir": Vector3(0.0, -1.0, -0.15).normalized(), "kb": 36.0, "stun": 1.0, "launch": "down", "heavy": true,
			"burst": true, "contact": e.center()})
	return await _wait_until(func() -> bool: return e.is_downed(), 2.5)


## 高速格斗自检 · 坠地追击 / 弹开气弹（`-- --duel-shot --spark --spark-otg [--touch]`），截图 duel_sp_5x_*：
##   坠星踏：把对手砸进地里 → 「攻」提示变「踏」→ 按下去俯冲踩实；同一次坠地不能补第二发；对手之后照常起身
##   剑雨灌顶：再砸一次 → 按「剑」，飞剑从坑上空插下去、最后一波炸开，耗灵力
##   弹开气弹：举着护体吃三发气弹（不掉血、耗灵力少）；不举护体、气弹快到时按「攻」抽回去打中对手；身边没有气弹时按「攻」照常出拳
func _spark_otg() -> void:
	var air := player.air
	cam.lock_turn = true          # 和实际游玩一样：镜头自己转向锁定的对手（砸下去之后要能看见坑）
	foe.hp_max = 99999.0
	foe.ai_enabled = false
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(50.0, 0.0, 50.0))
	var events := {}
	var on_ev := func(kind: String, _info: Dictionary) -> void:
		events[kind] = int(events.get(kind, 0)) + 1
	player.melee.combat_event.connect(on_ev)
	# ---- 坠星踏 ----
	var down: bool = await _otg_slam(foe, 6.0, 9.0)
	await get_tree().process_frame
	var ready: bool = air.otg_ready()
	var fhp: float = foe.hp
	var p_far := player.global_position
	air.press_attack()
	var st0: String = air.state_name()
	await _wait(0.07)
	await _shot(DUEL + "sp_50_stomp_dive")
	await _wait_until(func() -> bool: return air._stomp_ph == 1, 1.0)
	for i in 2:
		await get_tree().process_frame
	await _shot(DUEL + "sp_51_stomp_land")
	var again: bool = air.otg_ready()
	print("[spark] 坠星踏：对手砸进地里=%s 按钮提示「踏」=%s 出招「%s」；对手掉血 %d；主角从 %.0fm 外落到离对手 %.1fm；同一次坠地还能再补=%s（应为 false）" % [down, ready, st0,
			int(fhp - foe.hp), p_far.distance_to(foe.global_position), player.global_position.distance_to(foe.global_position), again])
	await _wait(0.5)
	await _shot(DUEL + "sp_52_stomp_after")
	await _wait(1.2)
	print("[spark] 　　踏完 1.7 秒后：对手状态 %s（应已起身）主角「%s」离地 %.1fm" % [foe.state_name(), air.state_name(), player.global_position.y])
	# ---- 剑雨灌顶 ----
	await _wait(1.0)
	down = await _otg_slam(foe, 6.0, 9.0)
	await get_tree().process_frame
	ready = air.otg_ready()
	fhp = foe.hp
	var mp0 := player.mp
	air.press_shot()
	await _wait(0.38)
	await _shot(DUEL + "sp_53_rain")
	await _wait_until(func() -> bool: return air._rain_t < 0.0, 1.5)
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_54_rain_land")
	print("[spark] 剑雨灌顶：对手砸进地里=%s 可补=%s；对手掉血 %d；灵力 %d -> %d；主角仍在空中 %.1fm 高" % [down, ready, int(fhp - foe.hp), int(mp0), int(player.mp),
			player.global_position.y])
	await _wait(2.4)
	# ---- 弹开气弹：护体中单手拨开 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -13.0))
	_spark_setup(foe, 13.0, 7.5)
	await _wait(0.5)
	events.clear()
	var php: float = player.melee.hp
	mp0 = player.mp
	air.press_guard()
	await _wait(0.4)       # 过了「刚按下护体 = 瞬身」的那一小段
	for i in 3:
		foe._fire_bolt(player.center())
		await _wait_until(func() -> bool: return foe._bolts.is_empty(), 1.5)
		if i == 1:
			await _shot(DUEL + "sp_55_swat_guard")
		await _wait(0.12)
	print("[spark] 护体中吃三发气弹：单手拨开 %d 次，气血 %d -> %d（应不掉），灵力 %d -> %d（一发耗 %d，硬挡是 6）" % [int(events.get("air_swat", 0)), int(php),
			int(player.melee.hp), int(mp0), int(player.mp), int(Player.AirMelee.Moves.SWAT_MP)])
	air.release_guard()
	await _wait(0.5)
	# ---- 弹开气弹：快打到时按「攻」抽回去 ----
	events.clear()
	fhp = foe.hp
	php = player.melee.hp
	foe._fire_bolt(player.center())
	var early: bool = air.swat_cue()
	await _wait_until(func() -> bool: return foe.bolt_eta(player.center()) <= 0.2, 1.5)
	var cue: bool = air.swat_cue()
	air.press_attack()
	var st1: String = air.state_name()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_56_swat_back")
	await _wait_until(func() -> bool: return foe._bolts.is_empty(), 1.5)
	await _wait(0.1)
	print("[spark] 气弹快到时按「攻」：刚发出来时提示=%s（应为 false）快到时提示「弹」=%s 抽回 %d 次，主角状态「%s」（没有冲出去出拳）气血 %d -> %d；对手掉血 %d 状态 %s" % [early, cue,
			int(events.get("air_swat", 0)), st1, int(php), int(player.melee.hp), int(fhp - foe.hp), foe.state_name()])
	await _wait(1.0)
	events.clear()
	air.press_attack()
	await _wait(0.15)
	print("[spark] 身边没有气弹时按「攻」：主角「%s」（照常出手），弹开 %d 次" % [air.state_name(), int(events.get("air_swat", 0))])
	player.melee.combat_event.disconnect(on_ev)
	await _wait(1.0)


## 逐境界量一招：start 出招，之后 secs 秒里记对手被打出去的最大速度 / 飞了多远、顿帧、镜头震动、空间扭曲的峰值、特效根下新冒出来的节点数
func _tier_measure(e: Node3D, start: Callable, secs: float) -> Dictionary:
	var added := [0]
	var on_add := func(n: Node) -> void:
		if n.get_parent() == Vfx.root:
			added[0] = int(added[0]) + 1
	get_tree().node_added.connect(on_add)
	var p0: Vector3 = e.global_position
	var out := {"spd": 0.0, "stop": 0.0, "trauma": 0.0, "warp": 0.0, "far": 0.0, "vfx": 0}
	start.call()
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		if e.has_method("velocity"):
			out["spd"] = maxf(float(out["spd"]), (e.call("velocity") as Vector3).length())
		out["stop"] = maxf(float(out["stop"]), Combat._stop)
		out["trauma"] = maxf(float(out["trauma"]), cam._trauma)
		out["warp"] = maxf(float(out["warp"]), Vfx.warp_k)
		out["far"] = maxf(float(out["far"]), e.global_position.distance_to(p0))
	get_tree().node_added.disconnect(on_add)
	out["vfx"] = int(added[0])
	return out


## 各境界战斗表现的逐阶段核对（`-- --duel-shot --spark --spark-tiers [--touch]`，配 `--rendering-method gl_compatibility` 看手机档），打印 [tier]：
##   地面（炼气 / 筑基 / 结丹）：对刀客出一记轻斩、一记重劈 —— 顿帧、镜头震动、新增特效节点
##   空战（结丹 ~ 大乘）：一记冲拳、一记蓄满的崩拳 —— 对手被打出去的速度和距离、顿帧、镜头震动、空间扭曲、特效节点；
##   　　　　　　　　　　一场对波 —— 主角 / 对手每秒出多少柄剑、同时在飞的剑数峰值、剑的大小、交汇光核的大小
## 截图 duel_tr_<境界>_hit（崩拳命中）/ _clash（对波中段），另拼两张总览 duel_tr_sheet_hit / _clash
func _spark_tiers() -> void:
	var air := player.air
	cam.lock_turn = true
	foe.hp_max = 9.0e6
	foe.ai_enabled = false
	foe.no_react = true
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(70.0, 0.0, 70.0))
	Sfx.play("ascend", -80.0)
	print("[tier] 渲染器 %s 手机画质档=%s" % [RenderingServer.get_current_rendering_method(), _mobile])
	# `--tiers=2,7`：只跑这几个境界的空战部分（查问题时省时间）
	var only: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tiers="):
			for part: String in a.get_slice("=", 1).split(","):
				only.append(int(part))
	# ---- 地面：炼气 / 筑基 / 结丹 ----
	if duelist != null and only.is_empty():
		duelist.ai_enabled = false
		duelist.block_chance = 0.0
		for ri: int in [0, 1, 2]:
			player.set_realm(ri, false)
			player.force_ground()
			player._ascend = -1.0
			await _wait(0.3)
			var line := "[tier] 地面 %s：" % str(player.realm["name"])
			for st: int in [0, 2]:
				duelist.demo_reset()
				player.global_position = duelist.global_position + Vector3(0.0, 0.0, 1.9)
				player.velocity = Vector3.ZERO
				player.face_now(0.0)
				cam.snap(0.5, CameraRig.PITCH_DEFAULT, 6.0)
				await _wait(0.5)
				var hp0: float = duelist.hp
				var gm: Dictionary = await _tier_measure(duelist, func() -> void: player.melee._start_attack(st), 0.7)
				line += "%s 伤害 %d 顿帧 %.3fs 震动 %.2f 特效节点 %d；" % ["轻斩" if st == 0 else "重劈", int(hp0 - duelist.hp), float(gm["stop"]), float(gm["trauma"]), int(gm["vfx"])]
				await _wait(0.6)
			print(line)
	# ---- 空战：结丹 ~ 大乘 ----
	_home()
	await _wait(0.3)
	for ri in range(2, Realm.count()):
		if not only.is_empty() and not only.has(ri):
			continue
		player.set_realm(ri, false)
		await _wait(0.3)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
		player._ascend = -1.0
		player.hero.set_glow(0.0, Color.WHITE)
		var nm := str(player.realm["name"])
		# 悬着不动的帧耗时（给后面对波的帧耗时当参照）
		var hs: Array = await _frame_stats(60)
		print("[tier] 悬停 %s：平均帧耗时 %.1fms 最长 %.1fms" % [nm, float(hs[0]), float(hs[1])])
		# 冲拳
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.2))
		_spark_setup(foe, 2.2, 7.0)
		foe.hp = foe.hp_max
		await _wait(0.5)
		var hp1: float = foe.hp
		var lm: Dictionary = await _tier_measure(foe, func() -> void: air._start_move("l1"), 0.6)
		var l_dmg := hp1 - foe.hp
		await _wait(0.8)
		# 蓄满的崩拳
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.2))
		_spark_setup(foe, 2.2, 7.5)
		foe.hp = foe.hp_max
		await _wait(0.5)
		hp1 = foe.hp
		var shot_done := [false]
		var shoot := func() -> void:
			if not shot_done[0] and air._hit_done and air.state == Player.AirMelee.A.SMASH:
				shot_done[0] = true
		get_tree().process_frame.connect(shoot)
		var hm: Dictionary = await _tier_measure(foe, func() -> void: air._start_smash("fwd", 1.0, false), 0.16)
		await _shot(DUEL + "tr_%d_%s_hit" % [ri, nm])
		var hm2: Dictionary = await _tier_measure(foe, func() -> void: pass, 1.0)
		get_tree().process_frame.disconnect(shoot)
		var h_dmg := hp1 - foe.hp
		print("[tier] 空战 %s：冲拳 伤害 %d 击退 %.1f m/s 顿帧 %.3fs 震动 %.2f 特效节点 %d ｜ 崩拳 伤害 %d 击飞 %.0f m/s 一秒飞出 %.0fm 顿帧 %.3fs 震动 %.2f 扭曲 %.3f 特效节点 %d" % [nm,
				int(l_dmg), float(lm["spd"]), float(lm["stop"]), float(lm["trauma"]), int(lm["vfx"]),
				int(h_dmg), maxf(float(hm["spd"]), float(hm2["spd"])), maxf(float(hm["far"]), float(hm2["far"])), maxf(float(hm["stop"]), float(hm2["stop"])),
				maxf(float(hm["trauma"]), float(hm2["trauma"])), maxf(float(hm["warp"]), float(hm2["warp"])), int(hm["vfx"]) + int(hm2["vfx"])])
		await _wait(1.6)
		# 对波
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -18.0))
		_spark_setup(foe, 18.0, 9.0)
		foe.hp = foe.hp_max
		foe.mp = 100.0
		await _wait(0.5)
		foe._start_volley(0.3)
		await _wait_until(func() -> bool: return air.warn_k() > 0.0, 2.0)
		air.press_shot()
		var in_c: bool = await _wait_until(func() -> bool: return air.in_clash(), 1.5)
		air.demo_mash = 5.0
		await _wait(0.9)        # 过了开场拉开距离那一段
		var n0: int = player.caster._emit_n
		var f0: int = foe._volley_n
		var peak := 0
		var size_max := 0.0
		var core := 0.0
		var t := 0.0
		var shot := false
		var frames := 0
		var u0 := Time.get_ticks_usec()
		var shot_us := 0
		while t < 1.6 and air.in_clash():
			await get_tree().process_frame
			t += get_process_delta_time()
			frames += 1
			var flying := 0
			for c: Node in Vfx.root.get_children():
				if c.get("ghost") == true:
					flying += 1
					size_max = maxf(size_max, float(c.get("size")))
			peak = maxi(peak, flying)
			if is_instance_valid(air._cfx) and air._cfx._core != null:
				core = maxf(core, air._cfx._core.global_basis.get_scale().x)
			if not shot and t >= 0.8:
				shot = true
				var su := Time.get_ticks_usec()
				await _shot(DUEL + "tr_%d_%s_clash" % [ri, nm])
				shot_us = Time.get_ticks_usec() - su
		var dur := maxf(t, 0.01)
		var ms := float(Time.get_ticks_usec() - u0 - shot_us) / 1000.0 / float(maxi(frames - 1, 1))
		print("[tier] 对波 %s：进入=%s 主角出剑 %.0f 柄/秒 对手出剑 %.0f 柄/秒 同时在飞的剑峰值 %d 剑的放大倍数 %.2f 交汇光核半径 %.2fm 扭曲 %.3f 平均帧耗时 %.1fms" % [nm, in_c,
				float(player.caster._emit_n - n0) / dur, float(foe._volley_n - f0) / dur, peak, size_max / Proj.SWORD_SCALE, core, Vfx.warp_k, ms])
		air.demo_mash = 12.0
		await _wait_until(func() -> bool: return not air.in_clash(), 9.0)
		air.demo_mash = 0.0
		await _wait(2.5)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
	print("[tier] 完")


# ---------- 高速格斗各表现的帧耗时探针（大厅里用；大世界那套见 _fp_*） ----------
var _pf_on := false
var _pf_last := 0
var _pf_ms: Array = []
var _pf_cpu := 0.0
var _pf_dc := 0.0
var _pf_dc_max := 0
var _pf_nodes := 0
var _pf_vfx := 0
var _pf_long: Array = []
var _pf_prev: Array = []
var _pf_added: Array = []      # 这一帧和上一帧新进场景树的节点（长帧时打印：看是哪个特效头一次上场）
var _pf_added_prev: Array = []


func _pf_node_added(n: Node) -> void:
	if _pf_on and _pf_added.size() < 10:
		var sc: Variant = n.get_script()
		var nm: String = (sc as Script).resource_path.get_file().get_basename() if sc != null else n.get_class()
		if not _pf_added.has(nm):
			_pf_added.append(nm)


func _pf_tick() -> void:
	var now := Time.get_ticks_usec()
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var vfx_n := Vfx.root.get_child_count()
	if _pf_last > 0:
		var ms := float(now - _pf_last) / 1000.0
		_pf_ms.append(ms)
		_pf_cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_pf_dc += float(dc)
		_pf_dc_max = maxi(_pf_dc_max, dc)
		_pf_nodes = maxi(_pf_nodes, nodes)
		_pf_vfx = maxi(_pf_vfx, vfx_n)
		if ms > 45.0 and _pf_long.size() < 8 and not _pf_prev.is_empty():
			_pf_long.append("%dms（特效节点%+d 节点%+d；新节点 %s）" % [int(ms), vfx_n - int(_pf_prev[0]), nodes - int(_pf_prev[1]),
					",".join(_pf_added_prev + _pf_added)])
	_pf_added_prev = _pf_added
	_pf_added = []
	_pf_prev = [vfx_n, nodes]
	_pf_last = now


func _pf_begin() -> void:
	_pf_ms = []
	_pf_cpu = 0.0
	_pf_dc = 0.0
	_pf_dc_max = 0
	_pf_nodes = 0
	_pf_vfx = 0
	_pf_long = []
	_pf_prev = []
	_pf_added = []
	_pf_added_prev = []
	_pf_last = 0
	_pf_on = true
	if not get_tree().node_added.is_connected(_pf_node_added):
		get_tree().node_added.connect(_pf_node_added)


## 结束采样并打印一行；返回 [中位, 95 分位, 最长, 主线程 ms/帧, 平均绘制调用]
func _pf_end(tag: String) -> Array:
	_pf_on = false
	var a := _pf_ms.duplicate()
	if a.is_empty():
		return [0.0, 0.0, 0.0, 0.0, 0.0]
	a.sort()
	var n := a.size()
	var sum := 0.0
	var over := [0, 0]
	for v: float in a:
		sum += v
		over[0] += 1 if v > 20.0 else 0
		over[1] += 1 if v > 33.4 else 0
	var med: float = a[n / 2]
	var p95: float = a[mini(int(float(n) * 0.95), n - 1)]
	print("[perf] %s：%d 帧 平均 %.1fms 中位 %.1f  95%% %.1f  最长 %.0f ｜ >20ms %d 帧 >33ms %d 帧 ｜ 绘制调用 平均 %d 峰值 %d ｜ 节点峰值 %d（特效 %d）%s" % [
			tag, n, sum / float(n), med, p95, float(a[n - 1]), over[0], over[1], int(_pf_dc / float(n)), _pf_dc_max, _pf_nodes, _pf_vfx,
			("  长帧：" + "；".join(_pf_long)) if not _pf_long.is_empty() else ""])
	return [med, p95, float(a[n - 1]), _pf_cpu / float(n), _pf_dc / float(n)]


## 高速格斗自检 · 手机档性能（`-- --duel-shot --spark --spark-perf --touch`，原生配 `--rendering-method gl_compatibility --disable-vsync`；
## 网页版用探针页传同样的参数，结果看浏览器控制台）。各表现各跑两遍（第一遍带着「头一次用到」的开销），打印 [perf]：
## 帧耗时的中位 / 95 分位 / 最长、超过 20 / 33 毫秒的帧数、主线程耗时、绘制调用、节点数峰值；觉醒的描边 / 空间波动另做同一进程里开 / 关交替的对比
func _spark_perf() -> void:
	var air := player.air
	cam.lock_turn = true
	foe.hp_max = 999999.0
	foe.ai_enabled = false
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(60.0, 0.0, 60.0))
	Sfx.play("ascend", -80.0)
	if _warm:
		# 和正式进游戏一样先走一遍载入预热（自检平时不走）：这样第一遍量到的才是玩家真会遇到的「头一次用」
		var tw0 := Time.get_ticks_msec()
		await _boot_warm()
		print("[perf] 载入预热用时 %d ms（%s）" % [Time.get_ticks_msec() - tw0, Warm.last_note])
		if player.st != Player.St.AIR:
			player.take_air()
		await _wait(1.0)
	print("[perf] 渲染器 %s  手机画质档=%s  3D 缩放 %.2f  窗口 %s  垂直同步=%s" % [RenderingServer.get_current_rendering_method(), _mobile,
			get_viewport().scaling_3d_scale, get_window().size, DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED])
	var quick := OS.get_cmdline_user_args().has("--perf-quick")      # 只跑第一遍的前两项 + 觉醒的拆分对比（查问题用）
	# 先原地环视一圈、再俯仰各看一眼：手机那套渲染里，场景里的东西也是第一次进画面才现编着色器。
	# 单独量这一段，后面各招式第一遍量到的就只剩招式自己的开销，不会把「镜头头一回转到某个方向」算进去
	cam.lock_turn = false
	_pf_begin()
	for i in 48:
		cam.yaw += TAU / 48.0
		cam.pitch = CameraRig.PITCH_DEFAULT + 0.5 * sin(float(i) / 48.0 * TAU)
		await _wait(0.06)
	cam.pitch = CameraRig.PITCH_DEFAULT
	_pf_end("原地环视一圈（场景里的东西头一回进画面）")
	cam.lock_turn = true
	for pass_i in (1 if quick else 2):
		var tail := " · 第%d遍" % (pass_i + 1)
		# 1 基准：两个人悬着不动
		player.set_realm(2, false)
		await _wait(0.3)
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
		_spark_setup(foe, 12.0, 7.5)
		await _wait(0.8)
		_pf_begin()
		await _wait(2.0)
		_pf_end("悬停（基准）" + tail)
		# 2 投技
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
		_spark_setup(foe, 3.0, 7.0)
		await _wait(0.4)
		foe._enter(AirFoe.S.GUARD, 8.0)
		foe._ungrab = 0.0
		Input.action_press("move_back")
		await get_tree().process_frame
		_pf_begin()
		air.press_attack()
		await _wait(0.5)
		Input.action_release("move_back")
		await _wait(1.6)
		_pf_end("擒拿抡摔" + tail)
		await _wait(1.2)
		if quick:
			break
		# 3 拳劲对拼
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
		_spark_setup(foe, 2.8, 8.0)
		await _wait(0.4)
		air.demo_mash = 9.0
		_pf_begin()
		air._start_brawl(foe)
		await _wait_until(func() -> bool: return not air.in_brawl(), 6.0)
		await _wait(0.8)
		_pf_end("拳劲对拼（换位 + 空间波动）" + tail)
		air.demo_mash = 0.0
		await _wait(1.5)
		# 4 砸地之后什么都不按（镜头朝下看着坑的基准：视野里的东西和平视时不一样，砸地本身也留下一个坑）
		await _otg_slam(foe, 6.0, 9.0)
		_pf_begin()
		await _wait(1.3)
		_pf_end("砸地后不补（镜头朝下的基准）" + tail)
		await _wait(1.5)
		# 4b 坠星踏
		await _otg_slam(foe, 6.0, 9.0)
		_pf_begin()
		air.press_attack()
		await _wait(1.3)
		_pf_end("坠星踏" + tail)
		await _wait(1.5)
		# 5 剑雨灌顶
		await _otg_slam(foe, 6.0, 9.0)
		_pf_begin()
		air.press_shot()
		await _wait(1.6)
		_pf_end("剑雨灌顶" + tail)
		await _wait(1.5)
		# 6 弹开气弹：护体拨三发 + 抽回一发
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -13.0))
		_spark_setup(foe, 13.0, 7.5)
		await _wait(0.4)
		air.press_guard()
		await _wait(0.4)
		_pf_begin()
		for i in 3:
			foe._fire_bolt(player.center())
			await _wait(0.5)
		air.release_guard()
		await _wait(0.2)
		foe._fire_bolt(player.center())
		await _wait_until(func() -> bool: return foe.bolt_eta(player.center()) <= 0.2, 1.5)
		air.press_attack()
		await _wait(0.9)
		_pf_end("弹开气弹（拨三发 + 抽回一发）" + tail)
		await _wait(0.8)
		# 7 觉醒：结丹（只有描边）和大乘（描边 + 空间波动）
		for ri: int in [2, 7]:
			player.set_realm(ri, false)
			await _wait(0.3)
			foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
			_spark_setup(foe, 12.0, 7.5)
			player._ascend = -1.0
			await _wait(0.5)
			air._awaken()
			await _wait(1.4)
			_pf_begin()
			await _wait(2.0)
			_pf_end("%s 觉醒中悬停" % str(player.realm["name"]) + tail)
			air.awake_t = 0.0
			await _wait(1.0)
		# 8 贴地遁光
		player.set_realm(3, false)
		_home()
		await _wait(0.3)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
		player.global_position.y = 1.0
		cam.snap(0.0, 0.0, 6.5)
		await _wait(0.2)
		var low := [true]
		var pin := func() -> void:
			if low[0]:
				player.global_position.y = 1.0
				player.velocity.y = 0.0
		get_tree().process_frame.connect(pin)
		player._air_to_fly()
		Input.action_press("move_forward")
		await _wait(0.4)
		_pf_begin()
		await _wait(1.8)
		_pf_end("贴地遁光（碎石轨迹）" + tail)
		Input.action_release("move_forward")
		await _wait(0.6)
		low[0] = false
		get_tree().process_frame.disconnect(pin)
		player.force_ground()
		_home()
		await _wait(0.5)
		player.take_air()
		await _wait(1.0)
	# 觉醒的描边 / 空间波动：同一进程里开、关交替着量（跨进程比不准），各四段
	for ri: int in ([7] if quick else [2, 7]):
		player.set_realm(ri, false)
		await _wait(0.3)
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
		_spark_setup(foe, 12.0, 7.5)
		player._ascend = -1.0
		await _wait(0.6)
		var on_ms: Array = []
		var off_ms: Array = []
		var on_dc := 0.0
		var off_dc := 0.0
		for c in 4:
			air._awaken()
			await _wait(1.3)
			_pf_begin()
			await _wait(0.8)
			_pf_on = false
			on_ms.append_array(_pf_ms)
			on_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
			air.awake_t = 0.0
			await _wait(1.0)
			_pf_begin()
			await _wait(0.8)
			_pf_on = false
			off_ms.append_array(_pf_ms)
			off_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
		on_ms.sort()
		off_ms.sort()
		var m_on: float = on_ms[on_ms.size() / 2]
		var m_off: float = off_ms[off_ms.size() / 2]
		print("[perf] %s 觉醒表现开 / 关交替（各 4 段）：帧耗时中位 %.2f / %.2f ms（差 %+.2f ms，%+.0f%%）；绘制调用 %d / %d（多 %d）" % [str(player.realm["name"]), m_on, m_off,
				m_on - m_off, 100.0 * (m_on - m_off) / maxf(m_off, 0.01), int(on_dc / 4.0), int(off_dc / 4.0), int((on_dc - off_dc) / 4.0)])
	# 大乘觉醒着不动，把描边、空间波动分别单独关掉，交替着量（各 5 段）：两样各占多少
	var AFx := Player.AirMelee.AwakenFx
	air._awaken()
	air.awake_t = 60.0
	await _wait(1.5)
	for which: String in ["描边", "空间波动", "上扬丝带"]:
		var a_ms: Array = []
		var b_ms: Array = []
		var a_dc := 0.0
		var b_dc := 0.0
		for c in 5:
			AFx.debug_no_line = false
			AFx.debug_no_warp = false
			AFx.debug_no_ribbon = false
			await _wait(1.2 if which == "上扬丝带" else 0.5)
			_pf_begin()
			await _wait(0.7)
			_pf_on = false
			a_ms.append_array(_pf_ms)
			a_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
			AFx.debug_no_line = which == "描边"
			AFx.debug_no_warp = which == "空间波动"
			AFx.debug_no_ribbon = which == "上扬丝带"
			await _wait(1.2 if which == "上扬丝带" else 0.5)
			_pf_begin()
			await _wait(0.7)
			_pf_on = false
			b_ms.append_array(_pf_ms)
			b_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
		a_ms.sort()
		b_ms.sort()
		var ma: float = a_ms[a_ms.size() / 2]
		var mb: float = b_ms[b_ms.size() / 2]
		print("[perf] 大乘觉醒中，单独关掉「%s」：帧耗时中位 %.2f → %.2f ms（这一样占 %+.2f ms）；绘制调用 %d → %d（占 %d）" % [which, ma, mb, ma - mb,
				int(a_dc / 5.0), int(b_dc / 5.0), int((a_dc - b_dc) / 5.0)])
	AFx.debug_no_line = false
	AFx.debug_no_warp = false
	AFx.debug_no_ribbon = false
	air.awake_t = 0.0
	print("[perf] 完")


## 量 n 帧：返回 [平均帧耗时 ms, 最长一帧 ms, 绘制调用数, 三角面数（千）]
func _frame_stats(n: int) -> Array:
	var worst := 0.0
	var sum := 0.0
	var last := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) / 1000.0
		last = now
		sum += ms
		worst = maxf(worst, ms)
	return [sum / float(n), worst, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0]


## 高速格斗自检 · 觉醒描边 / 空间波动 / 贴地遁光（`-- --duel-shot --spark --spark-aura [--touch]`，配 `--rendering-method gl_compatibility` 看手机档），截图 duel_sp_4x_*：
##   结丹 / 元婴 / 化神 / 大乘各暴气觉醒一次：描边开没开、元婴以上的空间波动开没开，各截一张近景；量觉醒前后的帧耗时和绘制调用；觉醒结束后两样都该收掉
##   贴地遁光：离地一米沿直线飞，沿途留下多少碎石、帧耗时；回头看一眼留下的痕迹；飞到六米高不该再出
func _spark_aura() -> void:
	var air := player.air
	foe.demo_reset(player.global_position + Vector3(60.0, 0.0, 60.0))
	rival.demo_reset(player.global_position + Vector3(-60.0, 0.0, 60.0))
	air.target = null
	air._engage = 0.0
	var k := 0
	for ri: int in [2, 3, 4, 7]:
		player.set_realm(ri, false)
		await _wait(0.4)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
		player._ascend = -1.0                      # 换境界那一下的全身泛光别带进截图里
		player.hero.set_glow(0.0, Color.WHITE)
		air.awaken = 0.0
		air.awake_t = 0.0
		cam.snap(0.6, CameraRig.PITCH_DEFAULT * 0.6, 4.6)
		await _wait(0.5)
		var s0: Array = await _frame_stats(40)
		if k == 0:
			Sfx.play("ascend", -80.0)                  # 自检不走载入预热：音效库第一次用到才合成（两百多毫秒），先垫掉，别算到觉醒头上
			await _wait(0.3)
		air._awaken()
		var s_hit: Array = await _frame_stats(6)       # 觉醒那一下（有没有现编着色器的卡顿）
		await _wait(1.6)
		var s1: Array = await _frame_stats(40)
		var line_on: bool = player.hero._mat.next_pass != null
		var warp: bool = air._awake_fx.warp_on()
		await _shot(DUEL + "sp_4%d_awaken_%s" % [k, str(player.realm["name"])])
		cam.snap(2.4, CameraRig.PITCH_DEFAULT * 0.3, 7.5)
		await _wait(0.45)
		await _shot(DUEL + "sp_4%d_awaken_%s_far" % [k, str(player.realm["name"])])
		print("[spark] %s 觉醒：描边=%s 空间波动=%s（元婴以上才有）；帧耗时 平均 %.1f -> %.1fms（觉醒那几帧最长 %.1fms）绘制调用 %d -> %d 面数 %.1fk -> %.1fk" % [
				str(player.realm["name"]), line_on, warp, float(s0[0]), float(s1[0]), float(s_hit[1]), int(s0[2]), int(s1[2]), float(s0[3]), float(s1[3])])
		air.awake_t = 0.0
		await _wait(1.0)
		print("[spark] 　　觉醒结束 1 秒后：描边=%s 空间波动=%s" % [player.hero._mat.next_pass != null, air._awake_fx.warp_on()])
		k += 1
	# ---- 贴地遁光 ----
	player.set_realm(3, false)
	_home()
	await _wait(0.3)
	if player.st != Player.St.AIR:
		player.take_air()
		await _wait(1.0)
	player.global_position.y = 1.0
	cam.snap(0.0, 0.0, 6.5)
	await _wait(0.2)
	var p0 := player.global_position
	player._air_to_fly()
	Input.action_press("move_forward")
	var hold_low := [true]
	var pin := func() -> void:
		if hold_low[0]:
			player.global_position.y = 1.0      # 钉在离地一米（镜头带俯仰，不钉住会越飞越高）
			player.velocity.y = 0.0
	get_tree().process_frame.connect(pin)
	await _wait(0.5)
	var sf: Array = await _frame_stats(30)
	await _shot(DUEL + "sp_45_dun_scrape")
	var rocks := 0
	if is_instance_valid(player._scar):
		rocks = player._scar.rocks_on_screen
	print("[spark] 贴地遁光：状态 %s 遁光=%s 速度 %.0f m/s 离地 %.1fm 已飞 %.0fm；地上的碎石 %d 块；帧耗时 平均 %.1fms 最长 %.1fms 绘制调用 %d" % [player.state_text(), player.dun_active,
			player.speed(), player.global_position.y, player.global_position.distance_to(p0), rocks, float(sf[0]), float(sf[1]), int(sf[2])])
	await _wait(0.5)
	Input.action_release("move_forward")
	await _wait(0.5)
	hold_low[0] = false
	cam.snap(PI, CameraRig.PITCH_DEFAULT, 9.0)
	await _wait(0.25)
	await _shot(DUEL + "sp_46_dun_scrape_trail")
	# 飞高了不该再出：抬到 6 米再飞一段，石块数不应再涨（旧的在一块块沉回去）
	await _wait(6.5)
	var left_n := 0
	if is_instance_valid(player._scar):
		left_n = player._scar.rocks_on_screen
	player.global_position.y = 6.0
	cam.snap(0.0, 0.0, 6.5)
	Input.action_press("move_forward")
	await _wait(1.2)
	Input.action_release("move_forward")
	var high_n := 0
	if is_instance_valid(player._scar):
		high_n = player._scar.rocks_on_screen
	print("[spark] 6.5 秒后旧碎石剩 %d 块（应为 0，都沉回去了）；离地 %.1fm 再飞一段后 %d 块（应为 0）" % [left_n, player.global_position.y, high_n])
	await _wait(0.5)


## 高速格斗自检 · 陨落：气血归零那一下立刻判死（之后打不到、不能操作、对手收手），随后送回大厅出生点满状态复活；
## 空战里死一次、地面上再死一次
func _spark_dead() -> void:
	var air := player.air
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	rival.ai_enabled = true
	_spark_setup(rival, 3.0, 7.0)
	rival._cd = 0.0
	await _wait(0.3)
	player.melee.hp = 4.0
	var hit := {"dmg": 10.0, "dir": Vector3(0.0, 0.0, 1.0), "heavy": true, "kb": 26.0, "contact": player.center()}
	var r1: int = air.receive_attack(rival, hit)
	var st1: String = air.state_name()
	var r2: int = air.receive_attack(rival, hit)       # 紧跟着的追击：应该打不到
	air.press_attack()
	air.press_guard()
	air.release_guard()
	player.request_blink()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_18_dead")
	var p_dead := player.global_position
	print("[spark] 空战里气血归零：这一下返回 %d，状态「%s」陨落=%s 身形隐去=%s；紧跟的追击返回 %d（-1 = 打不到）；按键之后仍是「%s」" % [r1, st1, player.dead,
			not player.visual.visible, r2, air.state_name()])
	await _wait(0.6)
	print("[spark] 陨落 0.6 秒后：对手状态 %s（应已收手）主角挪动 %.2fm 气血 %d" % [rival.state_name(), player.global_position.distance_to(p_dead), int(player.melee.hp)])
	var back: bool = await _wait_until(func() -> bool: return not player.dead and player.st == Player.St.GROUND, 8.0)
	await _wait(1.0)
	await _shot(DUEL + "sp_19_respawn")
	print("[spark] 回到大厅=%s 位置 %s（出生点）气血 %d 灵力 %d 身形可见=%s 状态 %s；对手血 %d/%d 状态 %s" % [back, player.global_position.snapped(Vector3.ONE * 0.1),
			int(player.melee.hp), int(player.mp), player.visual.visible, player.state_text(), int(rival.hp), int(rival.hp_max), rival.state_name()])
	var up: bool = player.take_air()
	await _wait(0.8)
	air.press_attack()
	await _wait(0.3)
	print("[spark] 复活后腾空=%s 出手「%s」" % [up, air.state_name()])
	# 地面上再死一次
	player.force_ground()
	_home()
	await _wait(0.4)
	player.melee.hp = 3.0
	var r3: int = player.melee.receive_attack(rival, {"dmg": 10.0, "heavy": false, "block_pst": 14.0, "hit_pst": 10.0})
	var st3: String = player.melee.state_name()
	var r4: int = player.melee.receive_attack(rival, {"dmg": 10.0, "heavy": false, "block_pst": 14.0, "hit_pst": 10.0})
	print("[spark] 地面上气血归零：返回 %d 状态「%s」陨落=%s；再打返回 %d" % [r3, st3, player.dead, r4])
	var back2: bool = await _wait_until(func() -> bool: return not player.dead, 8.0)
	await _wait(1.0)
	print("[spark] 地面陨落后复活=%s 位置 %s 气血 %d 状态 %s" % [back2, player.global_position.snapped(Vector3.ONE * 0.1), int(player.melee.hp), player.state_text()])


## 高速格斗自检 · 追身：把木人打飞后按「闪」高速飞过去（不是瞬移），追上即起空中连击
func _spark_homing(sb_home: Vector3) -> void:
	var air := player.air
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 5.0, 12.0)
	await _wait(0.3)
	sandbag.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.2, -1.0).normalized(), "kb": 42.0, "stun": 1.0, "launch": "fwd", "heavy": true})
	air._launched = sandbag
	air._launch_kind = "fwd"
	await _wait(0.3)
	var d_h := player.center().distance_to(sandbag.center())
	var mp_h := player.mp
	var homing: bool = air.try_homing()
	await _wait(0.06)
	var v_h := player.velocity.length()
	var st_h: String = air.state_name()
	print("[spark] 追身途中的后处理：边缘拖影强度 %.2f（原始速度线量 %.2f，近身对打按 %.0f%% 给）" % [cam.blur_strength, cam.rush_k, CameraRig.DUEL_RUSH * 100.0])
	await _shot(DUEL + "sp_09_homing")
	var caught: bool = await _wait_until(func() -> bool: return _air_state() == Player.AirMelee.A.ATTACK and air.move_id == "j1" and air._hit_done, 2.0)
	print("[spark] 追身：相距 %.1fm 时按「闪」= %s（%s）飞行速度 %.0f m/s 追上并截停=%s 木人浮空=%s 追击计次 %d 灵力 %d -> %d" % [d_h, homing, st_h, v_h,
			caught and not air._whiff, sandbag.is_juggled(), air._chase_n, int(mp_h), int(player.mp)])
	await _wait(1.5)


## 高速格斗自检的最后一项：一个按规则出手的「假玩家」（冲上去连点、偶尔护体 / 蓄力 / 带方向、看到提示有四成会瞬身、
## 挨打有四成半会挣脱）和 e 对打 secs 秒，统计双方用过的招、打出的伤害、最长连续被控时间。
func _spark_duel(e: AirFoe, secs: float, tag: String, place := true) -> void:
	var AM := Player.AirMelee
	var air := player.air
	var touch := OS.get_cmdline_user_args().has("--touch")
	if place:
		e.hp_max = 1600.0
		e.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
	e.ai_enabled = true
	e._cd = 1.0
	e._volley_cd = 12.0
	e._shoot_cd = 6.0
	_spark_setup(e, 12.0, 8.0)
	cam.lock_turn = true
	e.hit_log.clear()
	var ev0: Dictionary = _evc.duplicate()
	var p_seen := {}
	var f_seen := {}
	var p_ctrl := 0.0
	var p_ctrl_max := 0.0
	var f_ctrl := 0.0
	var f_ctrl_max := 0.0
	var p_lost := 0.0
	var f_lost := 0.0
	var php := 100.0
	var rhp: float = e.hp
	var think := 0.0
	var guard_until := -1.0
	var dir_until := -1.0
	var tt := 0.0
	var shots := 0
	while tt < secs:
		var dt := get_process_delta_time()
		tt += dt
		think -= dt
		var st := _air_state()
		p_seen[air.state_name()] = true
		f_seen[e.state_name()] = true
		var p_c := st == AM.A.HURT or st == AM.A.BLOWN or st == AM.A.CRUSH or st == AM.A.DOWN
		p_ctrl = p_ctrl + dt if p_c else 0.0
		p_ctrl_max = maxf(p_ctrl_max, p_ctrl)
		var rs2 := e.state
		var f_c := rs2 == AirFoe.S.STUN or rs2 == AirFoe.S.BLOWN or rs2 == AirFoe.S.JUGGLE or rs2 == AirFoe.S.CRUSH or rs2 == AirFoe.S.DOWN
		f_ctrl = f_ctrl + dt if f_c else 0.0
		f_ctrl_max = maxf(f_ctrl_max, f_ctrl)
		p_lost += maxf(php - player.melee.hp, 0.0)
		f_lost += maxf(rhp - e.hp, 0.0)
		if player.melee.hp < 35.0:
			player.melee.hp = 100.0      # 打不死：让这 40 秒一直打下去
		if e.hp < e.hp_max * 0.25:
			e.hp = e.hp_max
		php = player.melee.hp
		rhp = e.hp
		if player.st != Player.St.AIR:
			player.take_air()
		if guard_until > 0.0 and tt >= guard_until:
			guard_until = -1.0
			air.release_guard()
		if dir_until > 0.0 and tt >= dir_until:
			dir_until = -1.0
			Input.action_release("move_forward")
			Input.action_release("move_right")
		if think <= 0.0:
			think = 0.12
			var d := player.center().distance_to(e.center())
			if air.can_burst():
				if randf() < 0.25:
					air.press_guard()
					air.release_guard()
			elif air.vanish_cue() and guard_until < 0.0:
				if randf() < 0.3:
					air.try_vanish_press()
			elif air.counter_ready():
				air.press_attack()
			elif air.is_blown():
				if air.can_blink() and randf() < 0.25:
					player.request_blink()
			elif st == AM.A.DASH:
				if d < 16.0 and randf() < 0.4:
					air.press_attack()
			elif st == AM.A.IDLE and d > 9.0 and not e.is_launched():
				air.demo_dash = true
			elif st == AM.A.IDLE or st == AM.A.ATTACK or st == AM.A.SMASH:
				air.demo_dash = false
				var r := randf()
				if st == AM.A.IDLE and r < 0.07 and not e.is_launched():
					air.press_guard()
					guard_until = tt + 0.7
				elif st == AM.A.IDLE and r < 0.15 and not e.is_launched():
					air.demo_heavy("fwd", 0.45)
				else:
					if r > 0.8 and dir_until < 0.0:
						Input.action_press("move_forward" if r > 0.9 else "move_right")
						dir_until = tt + 0.25
					air.press_attack()
		if shots < 4 and tt > 6.0 + (secs - 8.0) / 4.0 * float(shots):
			shots += 1
			await _shot(DUEL + "sp_%s_%d" % [tag, shots])
		await get_tree().process_frame
	air.demo_dash = false
	air.release_guard()
	Input.action_release("move_forward")
	Input.action_release("move_right")
	e.ai_enabled = false
	var evs: Array = []
	for k: String in ["air_hit", "air_blocked", "air_launch", "air_chase", "air_vanish", "air_counter", "air_break", "air_crushed", "air_burst",
			"air_repelled", "air_parried", "air_tech", "air_guard", "air_hurt", "air_crash", "foe_burst", "foe_tech", "foe_vanish"]:
		var n := int(_evc.get(k, 0)) - int(ev0.get(k, 0))
		if n > 0:
			evs.append("%s×%d" % [k, n])
	print("[spark] 和「%s」（水平 %.2f）对打 %d 秒（%s）事件：%s" % [e.display_name, e.skill, int(secs), "触屏" if touch else "键鼠", "  ".join(evs)])
	print("[spark] 主角经历 %s" % [p_seen.keys()])
	print("[spark] 对手经历 %s" % [f_seen.keys()])
	print("[spark] 主角打掉对手 %d 血、自己掉 %d 血；最长连续被控：主角 %.2fs 对手 %.2fs；对手剩灵力 %d 罡气 %.1f 护体值 %.1f" % [int(f_lost), int(p_lost),
			p_ctrl_max, f_ctrl_max, int(e.mp), e.burst, e.guard_hp])
	print("[spark] 对手挨打时所处的状态：%s" % [e.hit_log])


## `-- --duel-shot --looks`：八个境界的装束各拍正面、背面两张（duel_look_<n>_front / back）
func _run_looks_demo() -> void:
	foe.ai_enabled = false
	rival.ai_enabled = false
	_home()
	await _wait(0.6)
	for i in Realm.count():
		player.set_realm(i, false)
		player.face_now(0.0)
		cam.snap(PI + 0.45, -0.1, 3.4)
		await _wait(0.5)
		await _shot(DUEL + "look_%d_front" % (i + 1))
		cam.snap(-0.5, -0.12, 3.6)
		await _wait(0.3)
		await _shot(DUEL + "look_%d_back" % (i + 1))
	get_tree().quit()


## `-- --duel-shot --yuanying`（大厅）/ `-- --raid-shot --raid-yuanying`（大世界）：结婴演出。不走雷劫，直接把境界设到元婴触发过场，
## 按七个分镜的时间点各拍一张（<前缀>yy_1_omen … yy_7_wide），放完再拍一张回到操作的画面；对照 _refs/yuanying_advance 里的参考图看
func _run_yuanying_demo(prefix: String, via_trib := false) -> void:
	var Cine = load("res://scripts/yuanying_cine.gd")
	if via_trib:
		# 走真实流程：外面已经起了元婴雷劫，这里等它收尾、把过场接上
		await _wait_until(func() -> bool: return Cine.playing != null, 60.0)
		print("[yy] 雷劫收尾接上过场=%s 主角离地 %.2f" % [Cine.playing != null, player.global_position.y - float(cam.floor_fn.call(player.global_position.x, player.global_position.z)) if cam.floor_fn.is_valid() else 0.0])
	else:
		player.set_realm(2, false)
		await _wait(0.5)
		cam.snap(cam.yaw, -0.15, 6.5)
		player.set_realm(3)
		await _wait(0.1)
	var marks := [[1.0, "0_rise"], [1.9, "1_omen"], [3.2, "2_sword"], [4.9, "3_pillar"], [6.9, "4a_break"], [7.9, "4_dawn"], [10.1, "5_face"], [12.7, "6_pull"], [14.7, "7_wide"], [16.0, "7b_fade1"], [16.7, "7c_fade2"], [17.3, "7d_fade3"], [18.0, "7e_down"]]
	for m: Array in marks:
		await _wait_until(func() -> bool: return Cine.playing == null or float(Cine.playing._t) >= float(m[0]), 25.0)
		if Cine.playing == null:
			print("[yy] 过场没有在播（在 %s 之前就结束了）" % m[1])
			break
		var c = Cine.playing
		print("[yy] %s t=%.2f 暗 %.2f 金 %.2f 云洞 %.2f 镜头离主角 %.0fm 视野 %.0f 帧率 %d" % [m[1], float(c._t), float(c.dark), float(c.gold), float(c.tear_k),
				cam.cam.global_position.distance_to(player.global_position), cam.cam.fov, int(Engine.get_frames_per_second())])
		await _shot(prefix + "yy_" + str(m[1]))
	await _wait_until(func() -> bool: return Cine.playing == null, 25.0)
	await _wait(0.8)
	await _shot(prefix + "yy_8_after")
	print("[yy] 过场结束：境界 %s 主角恢复处理=%s 镜头接管 %.2f 主角离地 %.2f" % [player.realm["name"], player.process_mode == Node.PROCESS_MODE_INHERIT, cam.cine_k,
			player.global_position.y - float(cam.floor_fn.call(player.global_position.x, player.global_position.z)) if cam.floor_fn.is_valid() else 0.0])
	if not via_trib:
		get_tree().quit()


## `-- --duel-shot --launchcam`：蓄满重击把木人打飞（上挑 / 平推 / 下砸）之后的自动镜头。镜头不摆机位、全程自动跟；
## 打飞后 0.25 / 0.7 / 1.4 秒各量一次：镜头离主角多远、木人飞出多远、两个人在不在画面里；再瞬身追上去量一次（duel_lc_*）
func _run_launchcam_demo() -> void:
	var AM := Player.AirMelee
	var air := player.air
	foe.ai_enabled = false
	rival.ai_enabled = false
	player.set_realm(4, false)
	await _wait(0.6)
	var vp := get_viewport().get_visible_rect()
	var seen := func(pos: Vector3) -> bool:
		return not cam.cam.is_position_behind(pos) and vp.grow(-8.0).has_point(cam.cam.unproject_position(pos))
	for kind: String in ["up", "fwd", "down"]:
		_home()
		await _wait(0.2)
		player.take_air()
		await _wait(0.8)
		sandbag.demo_reset(Vector3(-9.0, 9.0 if kind != "down" else 26.0, -13.0))
		player.global_position = sandbag.global_position + Vector3(0.0, 0.0, 9.0)
		player.velocity = Vector3.ZERO
		player.face_now(0.0)
		cam.lock_turn = true
		cam.snap(0.0, -0.1, 6.5)
		air._engage = 99.0
		air.target = sandbag
		await _wait(0.8)
		air.demo_heavy(kind, 1.2)
		var ok: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 3.0)
		var t_prev := 0.0
		for t: float in [0.25, 0.7, 1.4]:
			await _wait(t - t_prev)
			t_prev = t
			print("[lcam] %s 命中=%s 后 %.2fs：镜头离主角 %.1fm，木人离主角 %.1fm（被击飞=%s），主角在画面里=%s 木人在画面里=%s" % [kind, ok, t,
					cam.cam.global_position.distance_to(player.center()), sandbag.center().distance_to(player.center()), sandbag.is_launched(),
					seen.call(player.center()), seen.call(sandbag.center())])
			if t == 0.7:
				await _shot(DUEL + "lc_%s" % kind)
		if kind == "up":
			# 瞬身追上去接着打：镜头要跟着主角走
			var p0 := player.global_position
			air.press_attack()
			await _wait(0.45)
			print("[lcam] 瞬身追击 0.45s 后：主角挪了 %.1fm，镜头离主角 %.1fm，主角在画面里=%s" % [p0.distance_to(player.global_position),
					cam.cam.global_position.distance_to(player.center()), seen.call(player.center())])
			await _shot(DUEL + "lc_chase")
		await _wait(1.0)
	get_tree().quit()


## `-- --duel-shot --cape`：披风布料。站定背面近景 → 侧向跑动 → 急停 → 腾空悬停 → 空中疾飞，各拍一张（duel_cape_*），并打印布料那几帧的耗时
func _run_cape_demo() -> void:
	foe.ai_enabled = false
	rival.ai_enabled = false
	_home()
	player.set_realm(4, false)
	player.face_now(0.0)
	await _wait(1.5)
	cam.snap(-0.45, -0.1, 2.6)
	await _wait(0.3)
	await _shot(DUEL + "cape_0_stand")
	cam.snap(PI * 0.5, -0.08, 3.6)
	cam.yaw = PI * 0.5
	Input.action_press("move_left")
	await _wait(0.7)
	await _shot(DUEL + "cape_1_run")
	Input.action_release("move_left")
	await _wait(0.12)
	await _shot(DUEL + "cape_2_stop")
	await _wait(0.8)
	var cl: Variant = player.hero.cloth
	var t0 := Time.get_ticks_usec()
	if cl == null:
		print("[cape] 主角现在是皮肤模型（hero_skin.gd），没有披风；要测披风加 --block-hero")
	else:
		for i in 200:
			cl.tick(1.0 / 60.0)
		print("[cape] 布料一帧 %.3f ms（%d 质点）" % [float(Time.get_ticks_usec() - t0) / 200000.0, cl.N])
	_home()
	player.take_air()
	await _wait(1.2)
	cam.snap(-0.5, -0.05, 3.0)
	await _wait(0.4)
	await _shot(DUEL + "cape_3_hover")
	cam.snap(PI * 0.5, -0.08, 4.5)
	cam.yaw = PI * 0.5
	Input.action_press("move_left")
	Input.action_press("sprint")
	await _wait(0.8)
	await _shot(DUEL + "cape_4_fly")
	Input.action_release("sprint")
	Input.action_release("move_left")
	await _wait(0.5)
	get_tree().quit()


func _run_duel_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	if OS.get_cmdline_user_args().has("--looks"):
		await _run_looks_demo()
		return
	if OS.get_cmdline_user_args().has("--cape"):
		await _run_cape_demo()
		return
	if OS.get_cmdline_user_args().has("--launchcam"):
		await _run_launchcam_demo()
		return
	if OS.get_cmdline_user_args().has("--yuanying"):
		foe.ai_enabled = false
		rival.ai_enabled = false
		await _wait(0.8)
		await _run_yuanying_demo(DUEL)
		return
	if OS.get_cmdline_user_args().has("--flair"):
		await _run_flair_demo()
		return
	if OS.get_cmdline_user_args().has("--spark"):
		await _run_spark_demo()
		return
	if OS.get_cmdline_user_args().has("--zone"):
		await _run_zone_demo()
		return
	var AM := Player.AirMelee
	var air := player.air
	cam.lock_turn = false
	foe.ai_enabled = false
	await _wait(1.0)
	player.set_realm(4, false)   # 化神期
	rival.ai_enabled = false

	# 0. R15 定妆：正面 / 侧面 / 跑动
	cam.snap(PI, -0.08, 3.6)
	await _wait(0.4)
	await _shot(DUEL + "00_model_front")
	cam.snap(PI * 0.5, -0.08, 3.6)
	await _wait(0.2)
	await _shot(DUEL + "00_model_side")
	cam.snap(PI * 0.5, -0.08, 4.5)
	cam.yaw = PI * 0.5
	Input.action_press("move_left")
	await _wait(0.45)
	await _shot(DUEL + "00_model_run")
	Input.action_release("move_left")
	await _wait(0.3)

	# 1. 腾空，凌空架势
	_home()
	await _wait(0.2)
	player.take_air()
	await _wait(0.8)
	_duel_place(sandbag, 6.0, 5.0)
	air._engage = 99.0
	air.target = sandbag
	await _wait(0.5)
	await _shot(DUEL + "01_air_stance")

	# 2. 五段追身连击
	var hp0 := sandbag.hp
	for i in 5:
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		await _wait(0.02)
		await _shot(DUEL + "02_combo_%d" % (i + 1))
		print("[duel] 连击 %d %s：间距 %.2f 连击数 %d 木人血 %d" % [i + 1, air.state_name(),
				player.center().distance_to(sandbag.center()), air.combo, int(sandbag.hp)])
		if i < 4:
			await _wait(0.12)
	await _wait(0.1)
	print("[duel] 五段打完：木人被击飞=%s 速度 %.1f 总伤害 %d" % [sandbag.is_launched(), sandbag.velocity().length(), int(hp0 - sandbag.hp)])
	cam.snap(PI * 0.5, -0.06, 14.0)
	await _wait(0.12)
	await _shot(DUEL + "03_launched")

	# 3. 瞬身追击：挑飞 → 陨落砸地
	var n := 0
	while n < 2 and sandbag.is_launched():
		var ok: bool = await _duel_air_combo()     # 瞬身追击截停 → 空中连击 → 终结重击
		await _wait(0.02)
		await _shot(DUEL + "04_chase_%d" % (n + 1))
		print("[duel] 瞬身追击 %d：%s 命中=%s 木人速度 %s 灵力 %d" % [n + 1, air.state_name(), ok, sandbag.velocity(), int(player.mp)])
		n += 1
		await _wait(0.22)
	await _shot(DUEL + "05_meteor_cine")
	var crashed: bool = await _wait_until(func() -> bool: return sandbag.state == AirFoe.S.DOWN or sandbag.state == AirFoe.S.DEAD, 3.0)
	await _wait(0.06)
	await _shot(DUEL + "06_crash")
	print("[duel] 砸地=%s 木人状态 %s 血 %d 位置 %s 连击 %d" % [crashed, sandbag.state_name(), int(sandbag.hp), sandbag.global_position, air.combo])
	await _wait(1.2)

	# 4. 蓄力重击·崩拳（从 12 米外冲过去）
	sandbag.demo_reset(Vector3(-9.0, 7.0, -13.0))
	_duel_place(sandbag, 12.0, 9.0)
	air.target = sandbag
	await _wait(0.4)
	air.demo_heavy("fwd", 0.75)
	await _wait(0.55)
	await _shot(DUEL + "07_charge")
	await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH, 1.0)
	await _wait(0.06)
	await _shot(DUEL + "08_smash_dash")
	await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 1.5)
	await _shot(DUEL + "09_smash_hit")
	await _wait(0.03)
	await _shot(DUEL + "09_smash_hit_b")
	print("[duel] 崩拳：木人击飞=%s 速度 %.1f 血 %d" % [sandbag.is_launched(), sandbag.velocity().length(), int(sandbag.hp)])
	await _wait(1.6)

	# 5. 追身突进（25 米外按攻击）
	sandbag.demo_reset(Vector3(-9.0, 7.0, -13.0))
	_duel_place(sandbag, 25.0, 12.0)
	air.target = sandbag
	await _wait(0.4)
	air.press_attack()
	await _wait(0.16)
	await _shot(DUEL + "10_rush")
	var arrived: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK, 1.5)
	print("[duel] 追身突进：到位出手=%s 间距 %.2f" % [arrived, player.center().distance_to(sandbag.center())])
	await _wait(1.0)

	# 6. 对手出手：瞬身 / 护体 / 挨打
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	air.target = foe
	cam.snap(PI * 0.5, -0.06, 6.0)
	await _wait(0.5)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE, 2.0)
	air.press_guard()
	await _wait(0.12)
	await _shot(DUEL + "11_vanish")
	air.release_guard()
	print("[duel] 瞬身：对手状态 %s 主角位置在对手背后=%s 气血 %d" % [foe.state_name(),
			player.global_position.z < foe.global_position.z, int(player.melee.hp)])
	await _wait(1.5)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	player.face_now(0.0)
	await _wait(0.4)
	air.press_guard()
	await _wait(0.4)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE and foe._hit_done, 2.0)
	await _shot(DUEL + "12_guard")
	air.release_guard()
	print("[duel] 护体：气血 %d 灵力 %d" % [int(player.melee.hp), int(player.mp)])
	await _wait(1.2)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	await _wait(0.4)
	foe.force_attack(true)
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE and foe._hit_done, 2.5)
	await _wait(0.1)
	await _shot(DUEL + "13_blown")
	print("[duel] 挨重击：%s 气血 %d" % [air.state_name(), int(player.melee.hp)])
	await _wait(1.6)

	# 7. 飞剑点射 + 三式剑诀
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -14.0))
	air.target = foe
	player.face_now(0.0)
	cam.snap(0.5, -0.1, 7.0)
	player.mp = player.mp_max()
	await _wait(0.5)
	var fhp := foe.hp
	for i in 3:
		air.press_shot()
		await _wait(0.18)
	await _shot(DUEL + "14_sword_shot")
	await _wait(0.5)
	print("[duel] 飞剑点射 ×3：对手血 %d -> %d 灵力 %d" % [int(fhp), int(foe.hp), int(player.mp)])
	for i in 3:
		fhp = foe.hp
		air.press_skill(i)
		await _wait(0.22)
		await _shot(DUEL + "15_skill_%d" % (i + 1))
		await _wait(1.3)
		print("[duel] 剑诀 %d「%s」：对手血 %d -> %d 灵力 %d 冷却 %.1f" % [i + 1, air.skill_name(i), int(fhp), int(foe.hp), int(player.mp), air.cds[i]])

	# 7a. 飞剑连发（长按 E）打木人：看阵位齐射的队形
	sandbag.demo_reset(Vector3(-9.0, 7.0, -13.0))
	_duel_place(sandbag, 16.0, 11.0)
	air.target = sandbag
	player.mp = player.mp_max()
	await _wait(0.4)
	var shp := sandbag.hp
	Input.action_press("air_shot")
	await _wait(0.9)
	await _shot(DUEL + "17_volley_form")
	cam.snap(cam.yaw + 0.9, -0.1, 10.0)
	await _wait(0.6)
	await _shot(DUEL + "18_volley_side")
	Input.action_release("air_shot")
	print("[duel] 飞剑连发「%s」：木人血 %d -> %d 灵力 %d" % [player.caster.stage_name(), int(shp), int(sandbag.hp), int(player.mp)])
	await _wait(1.2)

	# 7a2. 与真人陪练飞剑对波：它先连发，主角按住 E 回敬，两股剑流对撞、相持（自动连点），把它轰穿
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -24.0))
	rival.ai_enabled = true
	rival._volley_cd = 0.0
	rival._cd = 99.0
	air.target = rival
	player.face_now(0.0)
	player.mp = player.mp_max()
	player.melee.hp = 100.0
	air.demo_mash = 10.0
	cam.snap(PI * 0.5, -0.06, 14.0)
	await _wait(0.3)
	# 对手先起手：主角这边时停 + 预警；等一会儿（真实时间）再点「剑」接波
	rival._start_volley(0.3)
	var t_w := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_w < 350:
		await get_tree().process_frame
	await _shot(DUEL + "19_clash_warn")
	print("[duel] 对波预警：窗口剩余 %.0f%% 时间倍率 %.2f 可接波=%s" % [air.warn_k() * 100.0, Engine.time_scale, air.can_accept_clash()])
	air.press_shot()
	var clashed: bool = await _wait_until(func() -> bool: return air.in_clash(), 3.0)
	var mp0 := player.mp
	# 第三者（木人）凑到交汇点旁边：应该被震开；它打主角 / 主角的对手，都应该打不进去
	sandbag.demo_reset(air.clash_point() + Vector3(4.0, 0.5, 0.0))
	var sb0: Vector3 = sandbag.global_position
	var r1: int = air.receive_attack(sandbag, {"dmg": 30.0, "dir": Vector3.RIGHT, "contact": player.center()})
	var r2: int = rival.air_hit(sandbag, {"dmg": 300.0, "dir": Vector3.RIGHT, "contact": rival.center()})
	await _wait(0.9)
	print("[duel] 对波中：旁人打主角返回 %d（-1 = 打不进）打对手返回 %d；旁人被震开 %.1fm；灵力 %d -> %d" % [r1, r2,
			sandbag.global_position.distance_to(sb0), int(mp0), int(player.mp)])
	await _shot(DUEL + "19_clash")
	await _wait(0.8)
	await _shot(DUEL + "19_clash_b")
	var rhp := rival.hp
	var u_mid := air.clash_u()
	await _wait_until(func() -> bool: return not air.in_clash(), 8.0)
	await _wait(0.05)
	await _shot(DUEL + "20_clash_end")
	var t_e := Time.get_ticks_msec()
	await _wait_until(func() -> bool: return cam.cine_k <= 0.001, 3.0)
	print("[duel] 对波结束后镜头交还用时 %d ms" % (Time.get_ticks_msec() - t_e))
	# 没接的情况：对手再发一轮，主角不按，应该挨打；挨打僵直中再点「剑」也能接上
	await _wait(2.0)
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -22.0))
	rival.ai_enabled = true
	rival._cd = 99.0
	player.melee.hp = 100.0
	rival._start_volley(0.3)
	var t_m := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_m < 2300:
		await get_tree().process_frame
	print("[duel] 不接波 2.3 秒：主角气血 %d 状态 %s 仍可接波=%s" % [int(player.melee.hp), air.state_name(), air.can_accept_clash()])
	air.press_shot()
	await _wait(0.2)
	print("[duel] 僵直中点「剑」：进入对波=%s" % air.in_clash())
	await _wait_until(func() -> bool: return not air.in_clash(), 8.0)
	await _wait(0.4)
	print("[duel] 飞剑对波：进入相持=%s 相持中交汇点 %.2f 陪练血 %d -> %d 被击飞=%s 扭曲强度 %.3f" % [clashed, u_mid, int(rhp), int(rival.hp),
			rival.is_launched(), air.WARP_BASE + air.WARP_STEP * float(player.realm_idx)])
	air.demo_mash = 0.0
	await _wait(2.5)

	# 7a3. 真人陪练进攻：连段 → 重击击飞 → 瞬身追击下砸 → 主角砸地成坑
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -5.0))
	rival._volley_cd = 99.0
	rival._cd = 0.0
	player.melee.hp = 100.0
	cam.snap(PI * 0.5, -0.1, 9.0)
	var seen2 := {}
	var downed := false
	var t2 := 0.0
	while t2 < 9.0 and not downed:
		seen2[air.state_name()] = true
		if _air_state() == AM.A.DOWN:
			downed = true
		await _wait(0.03)
		t2 += 0.03
	await _wait(0.12)
	await _shot(DUEL + "21_player_ground_break")
	print("[duel] 陪练进攻：主角经历 %s 砸地=%s 气血 %d" % [seen2.keys(), downed, int(player.melee.hp)])
	rival.ai_enabled = false
	await _wait(1.5)

	# 7a4. 聚气 → 觉醒
	air.awaken = 96.0
	air.demo_gather = true
	await _wait(0.35)
	await _shot(DUEL + "22_gather")
	await _wait_until(func() -> bool: return air.awake_t > 0.0, 2.0)
	air.demo_gather = false
	await _wait(0.12)
	await _shot(DUEL + "23_awaken")
	print("[duel] 觉醒：剩余 %.1fs 伤害基数 %.0f" % [air.awake_t, air._base()])
	await _wait(1.0)

	# 7b. 对手自由进攻 10 秒：主角悬停不动，看它追上来连打 / 远处放剑气（中途按住护体 3 秒）
	var was_air := player.st == Player.St.AIR
	if not was_air:
		# 上一步被砸到地面后可能已经落地（落地即脱战，大厅里的对手不打地面上的人）：重新腾空再测
		player.take_air()
		await _wait(0.9)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -20.0))
	foe.ai_enabled = true
	player.melee.hp = 100.0
	print("[duel] 对手自由进攻前：主角原本在空战=%s" % was_air)
	var seen := {}
	var tt := 0.0
	while tt < 10.0:
		seen[foe.state_name()] = true
		if tt > 5.0 and tt < 8.0 and not air.guard_held:
			air.press_guard()
		elif tt >= 8.0 and air.guard_held:
			air.release_guard()
		if absf(tt - 4.0) < 0.03:
			await _shot(DUEL + "16_foe_ai")
		await _wait(0.05)
		tt += 0.05
	foe.ai_enabled = false
	print("[duel] 对手自由进攻 10s：出现过的状态 %s 主角气血 %d 灵力 %d 间距 %.1f" % [seen.keys(), int(player.melee.hp),
			int(player.mp), player.center().distance_to(foe.center())])

	# 8. 落地
	cam.pitch = -1.1
	Input.action_press("move_forward")
	var landed: bool = await _wait_until(func() -> bool: return player.st == Player.St.GROUND, 4.0)
	Input.action_release("move_forward")
	print("[duel] 落地=%s 状态 %s" % [landed, player.state_text()])
	await _wait(0.3)
	get_tree().quit()


# ---------- 搜打撤自检截图（-- --raid-shot） ----------

const RAID := "raid_"
const RaidData := preload("res://scripts/raid_data.gd")


## 把主角放到 (x, z) 的地面上，等周围地块建好
func _raid_goto(p2: Vector2, yaw: float, up := 0.0) -> void:
	player.force_ground()
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(p2.x, level.ground(p2.x, p2.y) + 0.2 + up, p2.y)
	cam.snap(yaw, -0.18, 9.0)
	await level.prewarm(8.0)


func _raid_fps(tag: String) -> void:
	if not is_instance_valid(level) or not is_instance_valid(level.get("raid")):      # 2026-11-24 P_fix：演示角色陨落、局已结算回了主城（关卡 / 管理器已释放）
		print("[raid] %s：这一局已结算，不测帧率" % tag)
		return
	level.worst_frame_ms = 0.0
	var n0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	await _wait(2.0)
	var fps := float(Engine.get_frames_drawn() - n0) * 1000.0 / float(Time.get_ticks_msec() - t0)
	if not is_instance_valid(level) or not is_instance_valid(level.get("raid")):      # 2026-11-24 P_fix：等的这两秒里结算了
		print("[raid] %s：这一局已结算，不测帧率" % tag)
		return
	var rd = level.raid
	print("[raid] %s：区域 %s 帧率 %.0f 最长帧 %.0fms 小怪 %d 修士 %d 掉落 %d 绘制调用 %d 图元 %dk 地块 %d" % [tag,
			RaidData.REGIONS[int(rd.region)]["name"], fps, level.worst_frame_ms, rd._mobs.size(), rd._rivals.size(), rd._pickups.size(),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0), level.world.chunk_count()])


func _raid_census(tag: String) -> void:
	if not is_instance_valid(level) or not is_instance_valid(level.get("raid")):      # 2026-11-24 P_fix：同 _raid_fps（局已结算、管理器已释放）
		print("[raid] %s：这一局已结算，不点名" % tag)
		return
	var rd = level.raid
	var lines: Array = []
	for f: Variant in rd._rivals:
		if is_instance_valid(f):
			lines.append("%s(%s%s %dm)" % [f.display_name, "红名" if f.hostile else "白名", " 打怪中" if f._prey != null else "",
					int(f.global_position.distance_to(player.global_position))])
	var elites := 0
	for m: Variant in rd._mobs:
		if is_instance_valid(m) and m.elite:
			elites += 1
	print("[raid] %s：局内 %ds 难度系数 %.2f 怪等级 %d 导演点数 %d 小怪 %d（精英 %d）修士 %d：%s" % [tag, int(rd.run_t), rd.coeff(),
			rd.enemy_level(int(rd.region)), int(rd._credits), rd._mobs.size(), elites, rd._rivals.size(), " ".join(lines)])


## 自检要一路跑完：主角气血见底就补满（挨打的数值照常打印）
# ---------- 触屏自检 ----------

func _tt_touch(idx: int, vp_pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = get_viewport().get_final_transform() * vp_pos
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _tt_drag(idx: int, vp_pos: Vector2, bogus_rel := Vector2.ZERO) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = get_viewport().get_final_transform() * vp_pos
	ev.relative = bogus_rel      # 故意给一个串了的 relative（网页版多指时引擎就会给错），看镜头会不会被带跑
	Input.parse_input_event(ev)


## `-- --duel-shot --touch-test --touch`：多点触控的逻辑自检（合成触摸事件，不需要真手机）。逐项打印 通过 / 不通过：
## 摇杆 + 镜头同时动、第一根手指不再等于按住「攻击」、暂停期间抬手不卡摇杆、丢了抬起事件后再按一次能接管、同序号重复按下、按钮照常。
func _run_touch_test() -> void:
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	var vs := get_viewport().get_visible_rect().size
	var stick0 := Vector2(vs.x * 0.16, vs.y * 0.72)
	var look0 := Vector2(vs.x * 0.7, vs.y * 0.4)
	var ok_n := 0
	var all_n := 0
	var check := func(name: String, ok: bool, detail: String) -> void:
		print("[touch] %s %s｜%s" % ["通过" if ok else "不通过", name, detail])
	var two := func() -> void:
		await get_tree().process_frame
		await get_tree().process_frame
	# 1 摇杆按下推到右边
	_tt_touch(0, stick0, true)
	await two.call()
	_tt_drag(0, stick0 + Vector2(90.0, 0.0))
	await two.call()
	var r1 := Input.get_action_strength("move_right")
	check.call("摇杆推右", r1 > 0.6, "向右力度 %.2f" % r1)
	# 2 第一根手指（会被系统当成鼠标左键）不等于按住攻击
	check.call("推着摇杆不算按住攻击", not Input.is_action_pressed("attack"), "攻击按住=%s" % Input.is_action_pressed("attack"))
	# 3 另一根手指转镜头，两根交替动；引擎给的 relative 故意是错的
	var yaw0 := cam.yaw
	_tt_touch(1, look0, true)
	await two.call()
	var moved := 0.0
	for i in 10:
		_tt_drag(1, look0 + Vector2(12.0 * float(i + 1), 0.0), Vector2(-500.0, 300.0))
		_tt_drag(0, stick0 + Vector2(90.0, 6.0 * float(i % 3)), Vector2(400.0, 0.0))
		await get_tree().process_frame
		moved += 12.0
	await two.call()
	var want := -moved * 0.0052
	var got := angle_difference(yaw0, cam.yaw)
	var r3 := Input.get_action_strength("move_right")
	check.call("推摇杆的同时转镜头", absf(got - want) < 0.03 and r3 > 0.6, "镜头转了 %.3f（应为 %.3f）向右力度 %.2f" % [got, want, r3])
	# 4 镜头那根抬起，摇杆不受影响；摇杆抬起后归零
	_tt_touch(1, look0, false)
	await two.call()
	var r4 := Input.get_action_strength("move_right")
	_tt_touch(0, stick0, false)
	await two.call()
	check.call("各抬各的", r4 > 0.6 and Input.get_action_strength("move_right") < 0.01 and not touch._stick_on, "抬镜头后向右 %.2f，抬摇杆后向右 %.2f" % [r4,
			Input.get_action_strength("move_right")])
	# 5 推着摇杆时游戏暂停（走进择境门弹出菜单），暂停期间抬手
	_tt_touch(0, stick0, true)
	await two.call()
	_tt_drag(0, stick0 + Vector2(0.0, -90.0))
	await two.call()
	var f5 := Input.get_action_strength("move_forward")
	get_tree().paused = true
	await two.call()
	_tt_touch(0, stick0, false)
	await two.call()
	get_tree().paused = false
	await two.call()
	check.call("暂停期间抬手不卡摇杆", f5 > 0.6 and Input.get_action_strength("move_forward") < 0.01 and not touch._stick_on, "暂停前向前 %.2f，恢复后向前 %.2f 摇杆占用=%s" % [f5,
			Input.get_action_strength("move_forward"), touch._stick_on])
	# 6 抬起事件丢了：摇杆还占着；再按一根手指（不同序号）接管，抬起后归零
	_tt_touch(3, stick0, true)
	await two.call()
	_tt_drag(3, stick0 + Vector2(-90.0, 0.0))
	await two.call()
	var l6 := Input.get_action_strength("move_left")
	_tt_touch(7, stick0 + Vector2(20.0, 10.0), true)      # 3 号的抬起没来
	await two.call()
	var l6b := Input.get_action_strength("move_left")
	_tt_drag(7, stick0 + Vector2(110.0, 10.0))
	await two.call()
	var r6 := Input.get_action_strength("move_right")
	_tt_touch(7, stick0, false)
	await two.call()
	check.call("丢了抬起事件后再按能接管", l6 > 0.6 and l6b < 0.01 and r6 > 0.6 and Input.get_action_strength("move_right") < 0.01 and not touch._stick_on,
			"旧触点向左 %.2f → 接管后 %.2f → 新触点向右 %.2f → 抬起后 %.2f" % [l6, l6b, r6, Input.get_action_strength("move_right")])
	# 7 负的触点序号（苹果手机浏览器）照常能用
	_tt_touch(-1884, stick0, true)
	await two.call()
	_tt_drag(-1884, stick0 + Vector2(90.0, 0.0))
	_tt_touch(-77, look0, true)
	await two.call()
	var yaw7 := cam.yaw
	_tt_drag(-77, look0 + Vector2(60.0, 0.0))
	await two.call()
	var r7 := Input.get_action_strength("move_right")
	var d7 := angle_difference(yaw7, cam.yaw)
	_tt_touch(-1884, stick0, false)
	_tt_touch(-77, look0, false)
	await two.call()
	check.call("负的触点序号", r7 > 0.6 and absf(d7 + 60.0 * 0.0052) < 0.03 and not touch._busy(), "向右 %.2f 镜头 %.3f 全部松开=%s" % [r7, d7, not touch._busy()])
	# 8 按钮：推着摇杆点「攻」，按住期间算按住，抬起就松
	var atk := Vector2(vs.x - 165.0, vs.y - 165.0)
	_tt_touch(0, stick0, true)
	_tt_touch(2, atk, true)
	await two.call()
	var a8 := Input.is_action_pressed("attack")
	_tt_touch(2, atk, false)
	await two.call()
	var a8b := Input.is_action_pressed("attack")
	_tt_touch(0, stick0, false)
	await two.call()
	check.call("按钮照常", a8 and not a8b, "按住=%s 抬起后=%s" % [a8, a8b])
	print("[touch] 自检结束")
	get_tree().quit()


# ---------- 卡顿探针 ----------
var _hx_on := false
var _hx_tag := ""
var _hx_last := 0
var _hx_worst := 0.0
var _hx_t0 := 0


## 每帧量一次真实帧长（不受慢动作 / 顿帧的时间缩放影响）；超过 50ms 的帧当场打印出来
func _hx_tick() -> void:
	var now := Time.get_ticks_usec()
	if _hx_t0 == 0:
		_hx_t0 = now
	if _hx_last > 0:
		var ms := float(now - _hx_last) / 1000.0
		_hx_worst = maxf(_hx_worst, ms)
		if player.melee.hp < 70.0:
			player.melee.hp = 100.0      # 探针期间不死
		if ms > 50.0:
			print("[hx] 长帧 %dms @%s t=%.1fs" % [int(ms), _hx_tag, float(now - _hx_t0) / 1e6])
	_hx_last = now


func _hx_fire(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _hx_tap(action: String, n := 1, gap := 0.3, hold := 0.06) -> void:
	for i in n:
		_hx_fire(action, true)
		await _wait(hold)
		_hx_fire(action, false)
		await _wait(gap)


## `-- --raid-shot --raid-hitch [--touch]`（配 `--rendering-method gl_compatibility` 就是网页版 / 手机用的那套渲染）：首次卡顿排查。
## 进图后把一轮常见操作（刷怪、出招、命中、挨打、怪死掉落、开包、腾空、空战连击、重击、飞剑、剑诀、砸坑、突破……）各做两遍，
## 打印每一步里最长的一帧：第一遍是「冷」的、第二遍是「热」的，差得多的那几步就是第一次用到时在编译着色器 / 生成资源。
func _run_raid_hitch(rd: Variant) -> void:
	_hx_tag = "进图后静置"
	await _wait(2.0)
	print("[hx] 进图完成：到这里最长帧 %dms（含载入）；音效库已合成=%s 预热过=%s" % [int(_hx_worst), not Sfx._bank.is_empty(), Warm.done])
	rd._mob_root.process_mode = Node.PROCESS_MODE_INHERIT
	for m: Variant in rd._mobs.duplicate():
		if is_instance_valid(m):
			m.queue_free()
	rd._mobs.clear()
	var defs: Array = RaidData.REGIONS[0]["mobs"]
	var boss_def := int(RaidData.REGIONS[0]["boss"])
	var mob := [null]
	var front := func(dist: float) -> Vector3:
		var q: Vector3 = player.global_position + Basis(Vector3.UP, cam.yaw) * Vector3.FORWARD * dist
		q.y = level.ground(q.x, q.z)
		return q
	var spawn := func(def: int, elite: bool, dist: float) -> void:
		var m: Node3D = rd._spawn_mob(def, 0, front.call(dist), elite, 1, 50.0)
		mob[0] = m
	var steps: Array = [
		["刷出小怪", 0.8, func() -> void:
			player.set_realm(0, false)
			spawn.call(int(defs[0]), false, 2.4)],
		["地面三连击", 0.4, func() -> void: await _hx_tap("attack", 3, 0.34)],
		["格挡", 0.4, func() -> void: await _hx_tap("guard", 1, 0.2, 0.4)],
		["闪现", 0.6, func() -> void: await _hx_tap("sprint", 1, 0.2)],
		["小怪打中主角", 0.6, func() -> void:
			if is_instance_valid(mob[0]):
				mob[0]._hit_player(4.0, false, Vector3.BACK, false)],
		["怪死 + 掉落", 1.0, func() -> void:
			if is_instance_valid(mob[0]):
				mob[0]._take_raw(1.0e9, Vector3.FORWARD, true)],
		["捡掉落", 0.8, func() -> void:
			for pk: Variant in rd._pickups:
				if is_instance_valid(pk):
					player.global_position = pk.global_position + Vector3(0.0, 0.2, 0.0)
					break],
		["开关背包", 0.5, func() -> void:
			rd.hud.toggle_bag()
			await _wait(0.4)
			rd.hud.toggle_bag()],
		["飘字提示", 0.6, func() -> void: rd.hud.toast("卡顿探针 · 提示条", Color(0.9, 0.8, 0.5))],
		["刷出精英", 0.8, func() -> void: spawn.call(int(defs[1]), true, 5.0)],
		["刷出首领", 1.0, func() -> void: spawn.call(boss_def, false, 14.0)],
		["结丹：按攻腾空 + 空战连击", 0.6, func() -> void:
			player.set_realm(2, false)
			await _hx_tap("attack", 6, 0.3)],
		["空战蓄力重击", 1.0, func() -> void: await _hx_tap("attack", 1, 0.3, 0.9)],
		["飞剑点射", 0.6, func() -> void: await _hx_tap("air_shot", 2, 0.3)],
		["剑诀一", 1.4, func() -> void: await _hx_tap("skill_next", 1, 0.2)],
		["剑诀二", 1.4, func() -> void: await _hx_tap("skill_next", 1, 0.2)],
		["剑诀三", 1.6, func() -> void: await _hx_tap("skill_next", 1, 0.2)],
		["护体", 0.5, func() -> void: await _hx_tap("guard", 1, 0.2, 0.5)],
		["空中闪现", 0.6, func() -> void: await _hx_tap("sprint", 1, 0.2)],
		["砸地成坑", 1.2, func() -> void: Vfx.crater(front.call(8.0), 1.2)],
		["打死首领 + 遗藏", 1.2, func() -> void:
			for m: Variant in rd._mobs.duplicate():
				if is_instance_valid(m) and m.is_alive():
					m._take_raw(1.0e9, Vector3.FORWARD, true)],
		["落地", 0.8, func() -> void:
			player.force_ground()
			player.global_position.y = level.ground(player.global_position.x, player.global_position.z) + 0.1],
		["突破特效（筑基）", 2.2, func() -> void: player.set_realm(1)],
		["突破特效（化神）", 2.6, func() -> void: player.set_realm(4)],
	]
	var cold: Array = []
	var warm: Array = []
	for round_i in 2:
		for st: Array in steps:
			_hx_tag = "%s·第%d遍" % [st[0], round_i + 1]
			await _wait(0.25)
			_hx_worst = 0.0
			await (st[2] as Callable).call()
			await _wait(float(st[1]))
			(cold if round_i == 0 else warm).append(_hx_worst)
		await _wait(1.0)
	var lines: Array = []
	var cold_sum := 0.0
	for i in steps.size():
		var c: float = cold[i]
		var w: float = warm[i]
		cold_sum += maxf(c - maxf(w, 20.0), 0.0)
		lines.append("%s %d / %d%s" % [steps[i][0], int(c), int(w), "  ←" if c > maxf(w * 2.0, 45.0) else ""])
	print("[hx] 各步最长帧 ms（第一遍 / 第二遍）：\n  " + "\n  ".join(lines))
	print("[hx] 首次使用多花的时间合计 %dms；渲染器 %s" % [int(cold_sum), RenderingServer.get_current_rendering_method()])


# ---------- 持续战斗 / 高速飞行的帧耗时探针 ----------
var _fp_on := false
var _fp_last := 0
var _fp_ms := PackedFloat32Array()
var _fp_prev: Array = []
var _fp_log: Array = []
var _fp_thr := 25.0
var _fp_mon: Array = [0.0, 0.0, 0.0, 0.0, 0]
var _fp_added: Array = []      # 这一帧里新进场景树的节点（类名 / 脚本名 @ 父节点）


func _fp_node_added(n: Node) -> void:
	if _fp_on and _fp_added.size() < 40:
		var sc: Variant = n.get_script()
		var par := n.get_parent()
		_fp_added.append("%s@%s" % [(sc as Script).resource_path.get_file().get_basename() if sc != null else n.get_class(), str(par.name) if par != null else "?"])


## 每帧记一次真实帧长；长帧当场记下「这一帧里变了什么」（落地的地块、怪、特效节点、掉落、坑、节点总数、是不是在算地块）
func _fp_tick() -> void:
	var now := Time.get_ticks_usec()
	if player.melee.hp < 70.0:
		player.melee.hp = 100.0
	var w = level.world
	var rd = level.raid
	var cur: Array = [int(w.built), rd._mobs.size(), Vfx.root.get_child_count(), rd._pickups.size(), int(level.blast_n),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(w.far_built), int(Sfx.plays), float(rd._tick)]
	if _fp_last > 0:
		var ms := float(now - _fp_last) / 1000.0
		_fp_ms.append(ms)
		_fp_mon[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_fp_mon[1] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_fp_mon[2] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0
		_fp_mon[3] += float(cur[5])
		_fp_mon[4] += 1
		if ms > _fp_thr and _fp_log.size() < 14 and not _fp_prev.is_empty():
			_fp_log.append("%dms（地块+%d 色块+%d 怪%+d 特效%+d 掉落%+d 坑+%d 节点%+d%s）" % [int(ms), cur[0] - _fp_prev[0], cur[6] - _fp_prev[6],
					cur[1] - _fp_prev[1], cur[2] - _fp_prev[2], cur[3] - _fp_prev[3], cur[4] - _fp_prev[4], cur[5] - _fp_prev[5],
					" 算地块中" if w.busy() else ""])
			_fp_log[-1] = str(_fp_log[-1]) + "[音效+%d%s 流速%.2f]" % [cur[7] - _fp_prev[7], " 导演" if float(cur[8]) > float(_fp_prev[8]) else "", Engine.time_scale]
			if OS.get_cmdline_user_args().has("--fp-nodes") and not _fp_added.is_empty():
				_fp_log[-1] = str(_fp_log[-1]) + " 新节点：" + ",".join(_fp_added)
	_fp_added.clear()
	_fp_prev = cur
	_fp_last = now


func _fp_begin() -> void:
	_fp_ms = PackedFloat32Array()
	_fp_log.clear()
	_fp_prev.clear()
	_fp_mon = [0.0, 0.0, 0.0, 0.0, 0]
	_fp_last = 0
	_fp_on = true
	if not get_tree().node_added.is_connected(_fp_node_added):
		get_tree().node_added.connect(_fp_node_added)


func _fp_end(tag: String) -> void:
	_fp_on = false
	var a := Array(_fp_ms)
	if a.is_empty():
		return
	a.sort()
	var n := a.size()
	var sum := 0.0
	var over := [0, 0, 0]
	for v: float in a:
		sum += v
		over[0] += 1 if v > 20.0 else 0
		over[1] += 1 if v > 33.4 else 0
		over[2] += 1 if v > 50.0 else 0
	var k := maxf(float(_fp_mon[4]), 1.0)
	print("[fight] %s：%d 帧 平均 %.1fms（%.0f 帧/秒）中位 %.1f  95%% %.1f  99%% %.1f  最长 %.0f ｜ >20ms %d 帧  >33ms %d 帧  >50ms %d 帧 ｜ 脚本 %.2fms/帧 绘制调用 %d 图元 %dk 节点 %d" % [
			tag, n, sum / float(n), 1000.0 * float(n) / sum, a[n / 2], a[int(float(n) * 0.95)], a[int(float(n) * 0.99)], a[n - 1],
			over[0], over[1], over[2], float(_fp_mon[0]) / k, int(float(_fp_mon[1]) / k), int(float(_fp_mon[2]) / k), int(float(_fp_mon[3]) / k)])
	if not _fp_log.is_empty():
		print("[fight]   长帧：" + "；".join(_fp_log))


## `-- --raid-shot --raid-fight [--touch] [--sliced]`（配 `--rendering-method gl_compatibility` = 手机网页那套渲染）：
## 持续打一阵，看帧耗时的分布（不是只看平均帧率）：站着不动 → 炼气地面打一群小怪 → 结丹空战 + 飞剑 + 剑诀 → 化神空战 + 炸坑。
## 每一段打印 帧数 / 平均 / 中位 / 95% / 99% / 最长、超过 20 / 33 / 50 毫秒的帧数、脚本耗时、绘制调用，以及长帧当时场上变了什么。
func _run_raid_fight(rd: Variant) -> void:
	rd._credits = 0.0
	for m: Variant in rd._mobs.duplicate():
		if is_instance_valid(m):
			m.queue_free()
	rd._mobs.clear()
	await _raid_goto(Vector2(-46.0, 38.0), 0.0)
	await _wait(2.0)
	var defs: Array = RaidData.REGIONS[0]["mobs"]
	var ring := func(n: int, elite_n: int) -> void:
		for i in n:
			var a := TAU * float(i) / float(n)
			var q: Vector3 = player.global_position + Vector3(cos(a), 0.0, sin(a)) * (4.0 + 2.0 * float(i % 3))
			q.y = level.ground(q.x, q.z)
			var m: Node3D = rd._spawn_mob(int(defs[i % defs.size()]), 0, q, i < elite_n, 1, 30.0)
			rd._mobs.append(m)
			m.alert()
	var ground_only := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--fp-mute="):
			Vfx.mute = int(a.get_slice("=", 1))
		if a == "--fp-ground":
			ground_only = true
		if a == "--fp-nosfx":
			Sfx.root = null        # 排查：不放音效
		if a == "--fp-nohud":
			rd.hud.visible = false
			rd.hud.process_mode = Node.PROCESS_MODE_DISABLED
		if a == "--fp-still":
			# 排查：怪照常围上来打，主角不出手
			ring.call(5, 0)
			await _wait(0.6)
			_fp_begin()
			await _wait(12.0)
			_fp_end("主角不出手 · 5 只小怪围攻")
	_fp_begin()
	await _wait(4.0)
	_fp_end("站着不动")
	# 炼气：地面连击
	player.set_realm(0, false)
	ring.call(5, 0)
	await _wait(0.6)
	_fp_begin()
	for i in 10:
		await _hx_tap("attack", 3, 0.3)
		if i % 3 == 2:
			await _hx_tap("sprint", 1, 0.25)
	_fp_end("炼气 · 地面打 5 只小怪（特效屏蔽档 %d）" % Vfx.mute)
	if ground_only:
		return
	# 结丹：空战
	player.set_realm(2, false)
	ring.call(4, 1)
	await _wait(0.4)
	_fp_begin()
	for i in 7:
		await _hx_tap("attack", 4, 0.28)
		await _hx_tap("air_shot", 2, 0.25)
		if i % 2 == 1:
			await _hx_tap("skill_next", 1, 0.9)
		if i % 3 == 2:
			await _hx_tap("sprint", 1, 0.3)
	_fp_end("结丹 · 空战 + 飞剑 + 剑诀")
	# 化神：空战 + 炸坑
	player.set_realm(4, false)
	ring.call(4, 1)
	await _wait(0.4)
	_fp_begin()
	for i in 7:
		await _hx_tap("attack", 4, 0.28)
		await _hx_tap("skill_next", 1, 0.8)
		var q2: Vector3 = player.global_position + Vector3(cos(float(i) * 1.9), 0.0, sin(float(i) * 1.9)) * 9.0
		q2.y = level.ground(q2.x, q2.z)
		Vfx.crater(q2, 1.0)
		await _hx_tap("air_shot", 2, 0.25)
	_fp_end("化神 · 空战 + 剑诀 + 炸坑")
	for m: Variant in rd._mobs.duplicate():
		if is_instance_valid(m):
			m.queue_free()
	rd._mobs.clear()
	player.force_ground()
	await _wait(1.0)


## `-- --raid-shot --raid-vfxcost [--touch]`：各种命中特效「放一次」要多少 CPU 时间（一帧里连放 20 次取平均），
## 以及放出去之后那一帧 / 之后半秒里最长的一帧。找战斗里的尖峰用
func _run_raid_vfxcost(rd: Variant) -> void:
	rd._credits = 0.0
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	await _raid_goto(Vector2(-46.0, 38.0), 0.0)
	await _wait(1.5)
	var at := player.global_position + Vector3(0.0, 1.2, -3.0)
	var col := Realm.line_color(player.realm)
	var chips: Array = player.hero.chip_colors()
	var cases: Array = [
		["impact 轻击", func() -> void: Vfx.impact(at, Vector3.RIGHT, col, 0)],
		["impact 重击", func() -> void: Vfx.impact(at, Vector3.RIGHT, col, 1)],
		["blade_hit", func() -> void: Vfx.blade_hit(at, Vector3.RIGHT, col, 1.0)],
		["line_sparks ×1", func() -> void: Vfx.line_sparks(at, Vector3.UP, col, 6, 8.0)],
		["pixel hit_spark", func() -> void: Vfx.pixel("hit_spark", at, {"px": 0.024, "tint": col, "recolor": 0.6, "dir": Vector3.RIGHT})],
		["_burst_lines ×4", func() -> void: Vfx._burst_lines(at, 4, col, 0.32, 0.05, 0.42, 0.14)],
		["_sprite + _fade", func() -> void: Vfx._fade(Vfx._sprite(at, col, 1, 0.1), Vector3.ONE, 0.2)],
		["debris ×9", func() -> void: Vfx.debris(at, Vector3.UP, chips, 9, 5.0)],
		["damage_number", func() -> void: Vfx.damage_number(at, float(randi() % 900 + 100), col)],
		["hit（飞剑命中）", func() -> void: Vfx.hit(at, Vector3.RIGHT, col, 1.0)],
		["blade_clash", func() -> void: Vfx.blade_clash(at, Vector3.BACK, 1.0)],
		["art_hit", func() -> void: Vfx.art_hit(at, Vector3.RIGHT, col, 3, false)],
		["art_hit lite", func() -> void: Vfx.art_hit(at, Vector3.RIGHT, col, 3, true)],
		["shockwave", func() -> void: Vfx.shockwave(at, Vector3.RIGHT, col, 1.0)],
	]
	for round_i in 2:
		var lines: Array = []
		for c: Array in cases:
			await _wait(0.9)
			await get_tree().process_frame
			var t0 := Time.get_ticks_usec()
			for i in 20:
				(c[1] as Callable).call()
			var t1 := Time.get_ticks_usec()
			await get_tree().process_frame
			await get_tree().process_frame
			var t2 := Time.get_ticks_usec()
			var worst := 0.0
			var last := t2
			for f in 30:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				worst = maxf(worst, float(now - last) / 1000.0)
				last = now
			lines.append("%s：调用 %.0f µs/次，紧接着的两帧共 %.1f ms，之后最长帧 %.1f ms" % [c[0], float(t1 - t0) / 20.0, float(t2 - t1) / 1000.0, worst])
		print("[vfxcost] 第 %d 遍（每种一帧连放 20 次）：
  " % (round_i + 1) + "
  ".join(lines))


## `-- --raid-shot --raid-surge [--touch] [--surge-stats]`：起飞三段冲刺 + 遁光变焦 + 火爆尺寸。
## 筑基 / 结丹 / 元婴 / 炼虚 / 大乘各起飞一次、按住前进飞两秒多：每段音爆后拍一张（raid_sg<境界>_s<段>），巡航时再拍一张；
## 打印每段起步的速度和扭曲强度、这段时间里视野最宽到多少 / 镜头最近到多少、巡航时的视野和距离。
## 加 --surge-stats 不拍照，改成统计这两秒多的帧耗时（配手机档那套参数看有没有掉帧）。
## 最后在主角面前并排放一组火爆：左边是缩小前的尺寸、右边是现在的（raid_sg_fire），人站在中间当比例尺
func _run_raid_surge(rd: Variant) -> void:
	rd._credits = 0.0
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	rd._mob_root.visible = false
	var stats := OS.get_cmdline_user_args().has("--surge-stats")
	for ri: int in [1, 2, 3, 5, 7]:
		player.set_realm(ri, false)
		await _raid_goto(Vector2(0.0, 30.0), 0.0)
		await _wait(0.8)
		var yaw := PI * 0.5 + 0.35 * float(ri)
		cam.snap(yaw, -0.2, 6.5)
		player.surge_log.clear()
		player.toggle_flight()
		Input.action_press("move_forward")
		var seen := 0
		var t := 0.0
		var fov_max := 0.0
		var dist_min := 99.0
		var warp_max := 0.0
		var started := false
		while t < 2.5:
			await get_tree().process_frame
			if player.st != Player.St.FLY:
				continue
			if not started:
				started = true
				if stats:
					_fp_begin()
			t += get_process_delta_time()
			fov_max = maxf(fov_max, cam.cam.fov)
			dist_min = minf(dist_min, cam.cam.global_position.distance_to(player.center()))
			warp_max = maxf(warp_max, Vfx.warp_k)
			if player.surge_log.size() > seen:
				seen = player.surge_log.size()
				if not stats:
					await _wait(0.09)
					await _shot(RAID + "sg%d_s%d" % [ri, seen])
		var name: String = Realm.LIST[ri]["name"]
		if stats:
			_fp_end("%s 起飞三段冲刺（前 2.5 秒）" % name)
		else:
			await _shot(RAID + "sg%d_cruise" % ri)
		var parts: Array = []
		for e: Array in player.surge_log:
			parts.append("第 %d 段 %.0f m/s 扭曲 %.3f" % [int(e[0]) + 1, float(e[1]), float(e[2])])
		print("[surge] %s（遁速 %.0f，效果系数 %.2f）：%s ｜视野最宽 %.0f° 镜头最近 %.1f 米 扭曲峰值 %.3f ｜巡航 %.0f m/s 视野 %.0f° 镜头距离 %.1f 米 变焦=%s" % [name,
				float(Realm.LIST[ri]["speed"]), float(Realm.LIST[ri]["fx"]), "，".join(parts), fov_max, dist_min, warp_max,
				player.velocity.length(), cam.cam.fov, cam.cam.global_position.distance_to(player.center()), cam.vertigo_on])
		Input.action_release("move_forward")
		player.velocity = Vector3.ZERO
		player.force_ground()
		await _wait(0.4)
	if stats:
		return
	# 火爆尺寸对比：左旧右新
	player.set_realm(4, false)
	await _raid_goto(Vector2(-46.0, 38.0), 0.0)
	cam.snap(0.0, -0.12, 9.0)
	await _wait(0.6)
	var c := player.global_position + Vector3(0.0, 1.2, -5.0)
	var left := c + Vector3(-4.5, 0.0, 0.0)
	var right := c + Vector3(4.5, 0.0, 0.0)
	var fire := Color(1.0, 0.5, 0.15)
	Vfx.pixel("fire_burst", left - Vector3.UP * 0.03 * 55.0, {"px": 0.03, "lum_cut": 0.5})
	Vfx._fade(Vfx._sprite(left, Color(1.0, 0.75, 0.4), 1, 0.3), Vector3.ONE * 4.2, 0.25)
	Vfx.pixel("plasma", left, {"px": 0.034, "tint": fire, "recolor": 0.9, "to": 24})
	Vfx.fire_explode(right, Vector3.FORWARD, true)
	await _wait(0.2)
	await _shot(RAID + "sg_fire")
	print("[surge] 火爆对比图：左 = 缩小前（大火爆），右 = 现在（×%.2f）" % Vfx.FIRE_K)


## `-- --raid-shot --raid-fly [--touch] [--sliced]`：高速飞行时前方的地块跟不跟得上。
## 各境界按疾遁的速度直线飞一段，每帧数「镜头前方该有地的地块里，有几块还什么都没画」（真地形和色块都没有才算缺），顺带看帧耗时。
func _run_raid_fly(rd: Variant) -> void:
	rd._credits = 0.0
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	rd._mob_root.visible = false
	var w = level.world
	var runs: Array = [[2, 67.0, Vector2(1.0, 0.25)], [4, 135.0, Vector2(-0.3, -1.0)], [7, 315.0, Vector2(-1.0, 0.45)]]
	for r: Array in runs:
		player.set_realm(int(r[0]), false)
		await _raid_goto(Vector2.ZERO, 0.0)
		await _wait(1.0)
		var dir2: Vector2 = (r[2] as Vector2).normalized()
		var dir := Vector3(dir2.x, 0.0, dir2.y)
		var spd: float = r[1]
		var yaw := atan2(-dir.x, -dir.z)
		player.toggle_flight()
		await _wait(1.2)
		var miss := 0
		var miss_real := 0
		var total := 0
		var worst_miss := 0
		var t := 0.0
		var gone := 0.0
		var dist := minf(spd * 9.0, RaidData.PLAY_R - 60.0)
		var shot_done := false
		_fp_begin()
		while gone < dist:
			await get_tree().process_frame
			t += get_process_delta_time()
			# 只给速度，位移让主角自己的飞行逻辑去走（之前这里又手动挪了一遍，实际速度成了两倍）
			var p := player.global_position
			gone = Vector2(p.x, p.z).length()
			if gone > RaidData.PLAY_R - 40.0:
				break
			p.y = maxf(level.ground(p.x, p.z), 0.0) + 70.0
			player.global_position = p
			player.velocity = dir * spd
			cam.snap(yaw, -0.3, 12.0)
			# 前方 view_r 圈内（60° 扇面）的地块
			var k: Vector2i = w.key_of(p)
			var fm := 0
			for dx in range(-w.view_r, w.view_r + 1):
				for dz in range(-w.view_r, w.view_r + 1):
					var d := Vector2(float(dx), float(dz))
					if d.length() > float(w.view_r) or d.length() < 0.5 or d.normalized().dot(dir2) < 0.5:
						continue
					var key := k + Vector2i(dx, dz)
					if not w.has_land(key):
						continue
					total += 1
					if not w._chunks.has(key):
						miss_real += 1
						if not w.far_has(key):
							miss += 1
							fm += 1
			worst_miss = maxi(worst_miss, fm)
			if not shot_done and gone > dist * 0.6:
				shot_done = true
				_fp_on = false
				await _shot(RAID + "fly_%d" % int(spd))
				await _wait(0.3)
				_fp_last = 0
				_fp_on = true
		_fp_end("%s 疾遁 %d m/s（实测 %d m/s）直飞 %d 米" % [Realm.LIST[int(r[0])]["name"], int(spd), int(gone / maxf(t, 0.01)), int(gone)])
		print("[fly]   前方扇面的地块（采样 %d 块次）：真地形没到 %.1f%%，连色块都没有 %.1f%%（单帧最多缺 %d 块）；地块 %d 色块 %d" % [total,
				100.0 * float(miss_real) / maxf(float(total), 1.0), 100.0 * float(miss) / maxf(float(total), 1.0), worst_miss, w.chunk_count(), w.far_count()])
		player.velocity = Vector3.ZERO
		player.force_ground()
		await _wait(0.5)


func _raid_immortal() -> void:
	while level != null and level.raid != null and level.raid.running:
		if player.melee.hp < 30.0:
			player.melee.hp = 100.0
		await get_tree().create_timer(0.2).timeout


## `-- --raid-shot --raid-vista [--touch] [-- 只拍第几个机位…]`：各区域的地貌定妆。每个机位把主角摆到指定位置的半空、按给定朝向和俯角拍一张
## （raid_v<序号>_<名字>），并打印那里的帧率 / 图元 / 地块数。机位表：[名字, 位置, 离地高度, 朝向, 俯角, 镜头距离]
func _run_raid_vista(rd: Variant) -> void:
	rd._mob_root.visible = false
	var views := [
		["hub_spawn", Vector2(6.0, 14.0), 0.0, 0.5, -0.12, 7.0],
		["hub_town", Vector2(40.0, 120.0), 46.0, 0.25, -0.5, 26.0],
		["hub_harbor", Vector2(196.0, 196.0), 26.0, -2.356, -0.36, 24.0],
		["maple_valley", Vector2(60.0, -700.0), 50.0, 0.3, -0.4, 26.0],
		["maple_floor", Vector2(0.0, -640.0), 8.0, -0.6, -0.08, 12.0],
		["maple_sect", Vector2(34.0, -1010.0), 30.0, 0.16, -0.06, 30.0],
		["blood_plain", Vector2(700.0, 60.0), 44.0, -PI * 0.5 + 0.3, -0.36, 26.0],
		["blood_gate", Vector2(966.0, 14.0), 14.0, -PI * 0.5 - 0.1, -0.02, 24.0],
		["cloud_peaks", Vector2(-60.0, 720.0), 90.0, PI + 0.25, -0.34, 26.0],
		["cloud_sect", Vector2(-34.0, 1010.0), 30.0, PI - 0.14, -0.04, 30.0],
		["demon_rift", Vector2(-700.0, 60.0), 50.0, PI * 0.5 + 0.3, -0.4, 26.0],
		["demon_gate", Vector2(-968.0, -12.0), 14.0, PI * 0.5 + 0.08, -0.02, 24.0],
		["x12", Vector2.ZERO, 0.0, 0.0, 0.0, 8.0],
		["x13", Vector2.ZERO, 0.0, 0.0, 0.0, 8.0],
		["road_maple", Vector2(40.0, -470.0), 30.0, 0.2, -0.3, 26.0],
		["road_blood", Vector2(470.0, 40.0), 30.0, -PI * 0.5 + 0.2, -0.3, 26.0],
		["road_cloud", Vector2(-40.0, 470.0), 30.0, PI + 0.2, -0.3, 26.0],
		["road_demon", Vector2(-470.0, -40.0), 30.0, PI * 0.5 + 0.2, -0.3, 26.0],
	]
	# 再自动找两个机位：草原上的一处村落、峡谷的谷底（贴着谷壁看洞窟拱门）
	var w = level.world
	for cx in range(-2, 2):
		for cz in range(-2, 2):
			var e: Array = w._feat_at(cx, cz, 230.0, 91)
			var c: Vector2 = e[0]
			if str(views[12][0]) == "x12" and float(e[1]) >= 0.4 and c.length() < 330.0 and c.length() > 80.0 and w.height(c.x, c.y) > 20.0:
				views[12] = ["meadow_village", c + Vector2(26.0, 26.0), 16.0, 0.8, -0.3, 20.0]
	for xi in range(-200, 200, 6):
		if str(views[13][0]) == "x13" and w._shaped(float(xi), -760.0) < 0.0 and w._shaped(float(xi) + 26.0, -760.0) > 20.0:
			views[13] = ["canyon_floor", Vector2(float(xi) - 6.0, -760.0), 12.0, -PI * 0.5 + 0.35, 0.12, 18.0]
	var only: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.is_valid_int():
			only.append(int(a))
	for i in views.size():
		if not only.is_empty() and not only.has(i):
			continue
		var v: Array = views[i]
		var at: Vector2 = v[1]
		player.set_realm(1, false)     # 筑基：飞行时不破开地形
		await _raid_goto(at, float(v[3]))
		var fly_y: float = level.ground(at.x, at.y) + float(v[2]) if float(v[2]) >= 0.0 else -float(v[2])
		if absf(float(v[2])) > 0.5:
			player.toggle_flight()
			await _wait(0.4)
			player.global_position.y = fly_y
			player.velocity = Vector3.ZERO
		cam.snap(float(v[3]), float(v[4]), float(v[5]))
		await _wait(3.5)
		if absf(float(v[2])) > 0.5:
			player.global_position.y = fly_y
		await _wait(0.5)
		await _shot(RAID + "v%02d_%s" % [i, v[0]])
		await _wait(0.3)
		await _raid_fps("地貌 %s（地面高 %.0f）" % [v[0], level.ground(at.x, at.y)])
		var tb := Time.get_ticks_usec()
		var res: Dictionary = await w._build(w.key_of(player.global_position), 0)
		var tm := float(Time.get_ticks_usec() - tb) / 1000.0
		tb = Time.get_ticks_usec()
		await w._build(w.key_of(player.global_position), 1)
		print("[vista] %s：脚下这块地 近景网格 %.0f ms（%d 三角形），远景网格 %.0f ms" % [v[0], tm, (res["i"] as PackedInt32Array).size() / 3,
				float(Time.get_ticks_usec() - tb) / 1000.0])
		player.force_ground()


## 一张截图的亮度统计（按屏幕上看到的 sRGB 值算）：[平均亮度, 下半屏平均亮度, 近乎全黑的像素占比, 很暗的像素占比]
func _luma_stats(img: Image) -> Array:
	var s := img.duplicate() as Image
	s.resize(160, 90, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	var low := 0.0
	var black := 0
	var dark := 0
	for y in 90:
		for x in 160:
			var c := s.get_pixel(x, y)
			var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			sum += l
			if y >= 45:
				low += l
			if maxf(c.r, maxf(c.g, c.b)) < 0.1:
				black += 1
			if l < 0.16:
				dark += 1
	return [sum / 14400.0, low / 7200.0, float(black) / 14400.0, float(dark) / 14400.0]


## `--raid-light --light-diag`：在巢穴前的机位上逐项关掉 / 改一个光照因素，量画面亮度变多少（查「为什么这一档渲染器下这么暗」用）
func _light_diag(rd: Variant) -> void:
	var env: Environment = level.env
	var sun: DirectionalLight3D = level.sun
	rd.process_mode = Node.PROCESS_MODE_DISABLED      # 氛围不再每帧往回拉
	var wm: ShaderMaterial = level.world.mat
	var fill: Variant = wm.get_shader_parameter("fill_col")
	var amb_e := env.ambient_light_energy
	var tests := [
		["原样", func() -> void: pass, func() -> void: pass],
		["关主光的影子", func() -> void: sun.shadow_enabled = false, func() -> void: sun.shadow_enabled = true],
		["关主光", func() -> void: sun.visible = false, func() -> void: sun.visible = true],
		["环境光 ×2", func() -> void: env.ambient_light_energy = amb_e * 2.0, func() -> void: env.ambient_light_energy = amb_e],
		["环境光 0", func() -> void: env.ambient_light_energy = 0.0, func() -> void: env.ambient_light_energy = amb_e],
		["补光 0", func() -> void: wm.set_shader_parameter("fill_col", Vector3.ZERO), func() -> void: wm.set_shader_parameter("fill_col", fill)],
		["色调映射改线性", func() -> void: env.tonemap_mode = Environment.TONE_MAPPER_LINEAR, func() -> void: env.tonemap_mode = Environment.TONE_MAPPER_FILMIC],
		["关调色", func() -> void: env.adjustment_enabled = false, func() -> void: env.adjustment_enabled = true],
		["关雾", func() -> void: env.fog_enabled = false, func() -> void: env.fog_enabled = true],
		["辉光取反", func() -> void: env.glow_enabled = not env.glow_enabled, func() -> void: env.glow_enabled = not env.glow_enabled],
		["主光 ×4", func() -> void: sun.light_energy *= 4.0, func() -> void: sun.light_energy /= 4.0],
		["环境光 ×8", func() -> void: env.ambient_light_energy = amb_e * 8.0, func() -> void: env.ambient_light_energy = amb_e],
		["补光 = 1（直接看底色）", func() -> void: wm.set_shader_parameter("fill_col", Vector3.ONE), func() -> void: wm.set_shader_parameter("fill_col", fill)],
	]
	for t: Array in tests:
		(t[1] as Callable).call()
		await _wait(0.35)
		await RenderingServer.frame_post_draw
		var ls := _luma_stats(get_viewport().get_texture().get_image())
		print("[diag] %s：平均亮度 %.3f 下半屏 %.3f 近乎全黑 %.1f%% 很暗 %.1f%%" % [t[0], ls[0], ls[1], float(ls[2]) * 100.0, float(ls[3]) * 100.0])
		(t[2] as Callable).call()
	print("[diag] 渲染器 %s 辉光 %s 遮蔽 %s 调色 %s 曝光 %.2f 环境光 %.2f %s 主光 %.2f 影子 %.2f" % [RenderingServer.get_current_rendering_method(), env.glow_enabled,
			env.ssao_enabled, env.adjustment_enabled, env.tonemap_exposure, env.ambient_light_energy, str(env.ambient_light_color), sun.light_energy, sun.shadow_opacity])
	rd.process_mode = Node.PROCESS_MODE_INHERIT


## `-- --raid-shot --raid-z [--touch]`：Z 键（「诀」，三式剑诀轮放）自检。
##   1 共用冷却：腾空后 0.3 秒一下连按 Z 三次，应该只放出第一式；之后每等够冷却再按一下，依次放出二式、三式。
##     每次打印放的是第几式、三式的冷却剩余、灵力
##   2 不切镜头：第三式出手后的 1.2 秒里，演出镜头接管的程度（cam.cine_k）和时间流速的最低值——应该一直是 0 和 1（raid_z_3：第三式出手 0.25 秒时的画面）
func _run_raid_z(rd: Variant) -> void:
	rd._credits = -100000.0      # 导演不再刷怪
	for m: Variant in rd._mobs.duplicate():
		if is_instance_valid(m):
			m.queue_free()
	rd._mobs.clear()
	for f: Variant in rd._rivals.duplicate():
		if is_instance_valid(f):
			f.queue_free()
	rd._rivals.clear()
	await _raid_goto(Vector2(-46.0, 38.0), 0.0)
	player.set_realm(4, false)
	await _wait(0.5)
	var q: Vector3 = player.global_position + Vector3(0.0, 0.0, -12.0)
	q.y = level.ground(q.x, q.z)
	var mob: Node3D = rd._spawn_mob(int(RaidData.REGIONS[0]["mobs"][0]), 0, q, false, 1, 400.0)
	mob.set_process(false)
	rd._mobs.append(mob)
	player.take_air()
	await _wait(1.0)
	var air := player.air
	player.mp = player.mp_max()
	var cast: Array = []
	var on_ev := func(kind: String, info: Dictionary) -> void:
		if kind == "air_skill":
			cast.append(int(info["idx"]) + 1)
	player.melee.combat_event.connect(on_ev)
	for i in 3:
		await _hx_tap("skill_next", 1, 0.24)
	print("[z] 0.3 秒一下连按 Z 三次：放出的招式 %s（应该只有第 1 式）；三式冷却剩余 %.1f / %.1f / %.1f 秒；灵力 %.0f / %.0f" % [str(cast), air.cds[0], air.cds[1], air.cds[2],
			player.mp, player.mp_max()])
	for want: int in [2, 3]:
		await _wait(float(air.cds[0]) + 0.15)
		player.mp = player.mp_max()
		var n0 := cast.size()
		_hx_fire("skill_next", true)
		await _wait(0.06)
		_hx_fire("skill_next", false)
		var cine_max := 0.0
		var ts_min := 1.0
		var t := 0.0
		var shot_done := false
		while t < 1.2:
			await get_tree().process_frame
			t += get_process_delta_time() / maxf(Engine.time_scale, 0.05)
			cine_max = maxf(cine_max, cam.cine_k)
			ts_min = minf(ts_min, Engine.time_scale)
			if want == 3 and not shot_done and t >= 0.25:
				shot_done = true
				await _shot(RAID + "z_3")
		print("[z] 冷却好了再按一下：放出第 %s 式（应为第 %d 式）；之后三式冷却 %.1f / %.1f / %.1f 秒，按钮进度 %.2f；这 1.2 秒里演出镜头接管最多 %.2f（应为 0），时间流速最低 %.2f（应为 1）" % [
				str(cast[cast.size() - 1]) if cast.size() > n0 else "无", want, air.cds[0], air.cds[1], air.cds[2], air.art_cd(), cine_max, ts_min])
	player.melee.combat_event.disconnect(on_ev)


## `-- --raid-shot --raid-ai [--touch]`：大世界 AI 布局自检。在草原和血色禁地各站 60 秒不动手（主角无敌、导演照常刷），
## 每 10 秒数一次：在场的怪 / 修士各几个、最近的离主角多远、几个正在打主角；全程数修士主动起手连发飞剑（拉人对波）的次数（应为 0）。
## 最后把一只普通怪、一只精英、一头首领摆在主角身边拍一张看体型（raid_ai_size）。
func _run_raid_ai(rd: Variant) -> void:
	var AF = load("res://scripts/air_foe.gd")
	for spot: Array in [["木兰草原", Vector2(60.0, 40.0)], ["血色禁地", Vector2(820.0, 30.0)]]:
		for m: Variant in rd._mobs.duplicate():
			if is_instance_valid(m):
				m.queue_free()
		rd._mobs.clear()
		for f: Variant in rd._rivals.duplicate():
			if is_instance_valid(f):
				f.queue_free()
		rd._rivals.clear()
		rd._credits = 70.0
		rd.run_t = 60.0          # 过了开局的保护期：红名修士可以来找麻烦了
		await _raid_goto(spot[1], 0.0)
		var volleys := 0
		var in_volley := {}
		var hits0: float = player.melee.hp
		var t := 0.0
		var next := 10.0
		var peak_m := 0
		var peak_r := 0
		var near_sum := 0.0
		var near_n := 0
		while t < 60.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			for f: Variant in rd._rivals:
				if not is_instance_valid(f):
					continue
				var v: bool = f.state == AF.S.VOLLEY
				if v and not in_volley.has(f):
					volleys += 1
				if v:
					in_volley[f] = true
				else:
					in_volley.erase(f)
			if t >= next:
				next += 10.0
				var p := player.global_position
				var nm := 0
				var hostile_m := 0
				var dm := 1.0e9
				for m: Variant in rd._mobs:
					if is_instance_valid(m) and m.is_alive():
						nm += 1
						dm = minf(dm, m.global_position.distance_to(p))
						if m.is_hostile() and not m._target_valid():      # 被别的修士引走的不算
							hostile_m += 1
				var nr := 0
				var red := 0
				var on_me := 0
				var dr := 1.0e9
				for f: Variant in rd._rivals:
					if is_instance_valid(f) and f.is_alive():
						nr += 1
						dr = minf(dr, f.global_position.distance_to(p))
						if f.hostile:
							red += 1
						if f.is_hostile() and f._prey == null:
							on_me += 1
				peak_m = maxi(peak_m, nm)
				peak_r = maxi(peak_r, nr)
				if dr < 1.0e8:
					near_sum += dr
					near_n += 1
				print("[ai] %s %2.0fs：怪 %d 只（冲着主角来的 %d，最近 %.0f 米）｜修士 %d 个（红名 %d，正在打主角 %d，最近 %.0f 米）" % [spot[0], t, nm, hostile_m,
						dm if dm < 1.0e8 else -1.0, nr, red, on_me, dr if dr < 1.0e8 else -1.0])
		print("[ai] %s 小结：同时在场最多 怪 %d 只 / 修士 %d 个；最近的修士平均离主角 %.0f 米；修士主动起手连发飞剑 %d 次（应为 0）" % [spot[0], peak_m, peak_r,
				near_sum / maxf(float(near_n), 1.0), volleys])
	# 体型：普通（数据表里最大的那种）、精英、首领各一只，站在主角身边
	rd._credits = -100000.0
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	for m: Variant in rd._mobs.duplicate():
		if is_instance_valid(m):
			m.queue_free()
	rd._mobs.clear()
	for f: Variant in rd._rivals.duplicate():
		if is_instance_valid(f):
			f.queue_free()
	rd._rivals.clear()
	await _raid_goto(Vector2(60.0, 40.0), 0.0)
	var p0 := player.global_position
	var txt := ""
	var line := [[8, false, -7.0], [9, true, -3.0], [10, false, 3.5], [11, false, 9.0]]
	for e: Array in line:
		var q := p0 + Vector3(float(e[2]), 0.0, -7.0)
		q.y = level.ground(q.x, q.z)
		var m: Node3D = rd._spawn_mob(int(e[0]), 0, q, bool(e[1]), 1)
		m.rotation.y = PI
		txt += " %s 体型 %.2f 头顶 %.1f 米" % [m.display_name, float(m._size), float(m._top)]
	cam.snap(0.0, -0.1, 11.0)
	await _wait(1.0)
	print("[ai] 体型（主角身高约 1.8 米）：%s" % txt)
	await _shot(RAID + "ai_size")


## `-- --raid-shot --raid-loop [--touch]`：循环世界自检（raid_data.gd 的 LOOP：大世界上下左右首尾相接，没有边界）。
##   1 地形是不是周期的：随机点的高度和隔一整圈的点对不对得上；方块四条边的接缝两侧高度连不连着
##   2 朝东 / 南 / 西北一直飞一圈多：每 60 米落一次脚，看有没有被推回来、一路经过哪些区域、外海有多宽
##   3 在地上按住「前」从东海岸一直走过接缝：看有没有卡住
##   4 绕出去一整圈之后：传送阵、巢穴标记是不是跟着换到了身边这一圈；回到出生点的像，脚下是不是同一块地
##   截图 raid_loop_1_coast（东海岸）/ 2_sea（外海）/ 3_seam（接缝上）/ 4_far（对面的坠魔谷西岸）/ 5_home（绕回出生点）
func _run_raid_loop(rd: Variant) -> void:
	var w = level.world
	var L: float = RaidData.LOOP
	var H: float = RaidData.HALF
	rd._credits = -100000.0      # 导演不再刷怪
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	for i in 4000:
		var x := rng.randf_range(-H, H)
		var z := rng.randf_range(-H, H)
		worst = maxf(worst, absf(w.height(x, z) - w.height(x + L, z - 2.0 * L)))
	var seam := 0.0
	var seam_land := 0
	for i in int(L / 2.0):
		var t := (float(i) + 0.5) * 2.0 - H
		var a: float = w.height(H - 1.0, t)
		var b: float = w.height(H + 1.0, t)
		var c: float = w.height(t, H - 1.0)
		var d: float = w.height(t, H + 1.0)
		seam = maxf(seam, maxf(absf(a - b), absf(c - d)))
		if a > 0.0 or c > 0.0:
			seam_land += 1
	print("[loop] 周期：随机 4000 点隔一整圈的高度最大差 %.3f 米；接缝两侧相邻格最大高差 %.2f 米，接缝上露出水面的格子 %d 个（应为 0）" % [worst, seam, seam_land])
	# 2 朝几个方向一直飞
	for dv: Vector2 in [Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(-0.7071, -0.7071)]:
		var names: Array = []
		var pushed := 0.0
		var sea_a := -1.0
		var sea_b := -1.0
		var s := 0.0
		while s <= L * 1.25:
			var q := dv * s
			var want := Vector3(q.x, w.height(q.x, q.y) + 30.0, q.y)
			player.global_position = want
			player.velocity = Vector3.ZERO
			await get_tree().physics_frame
			await get_tree().physics_frame
			var got := player.global_position
			pushed = maxf(pushed, Vector2(got.x - want.x, got.z - want.z).length())
			var nm: String = RaidData.REGIONS[RaidData.region_at(q.x, q.y)]["name"]
			var land: bool = w.height(q.x, q.y) > 0.5
			if RaidData.land_r(q.x, q.y) > RaidData.PLAY_R and not land:
				nm = "外海"
			if names.is_empty() or str(names.back()) != nm:
				names.append(nm)
			if nm == "外海" and sea_a < 0.0:
				sea_a = s
			if nm != "外海" and sea_a >= 0.0 and sea_b < 0.0:
				sea_b = s
			s += 60.0
		print("[loop] 朝 (%.1f, %.1f) 飞 %.0f 米：被推回最多 %.2f 米（应为 0）；一路经过 %s；第一段外海宽约 %.0f 米" % [dv.x, dv.y, L * 1.25, pushed,
				" → ".join(names), sea_b - sea_a])
	# 截图：东海岸 → 外海 → 接缝 → 对岸
	var shots := [["1_coast", RaidData.PLAY_R - 40.0, 26.0], ["2_sea", RaidData.PLAY_R + 190.0, 22.0], ["3_seam", H, 22.0], ["4_far", L - RaidData.PLAY_R - 170.0, 30.0]]
	for sh: Array in shots:
		await _raid_goto(Vector2(float(sh[1]), 40.0), -PI * 0.5, float(sh[2]))
		player.take_air()
		await _wait(1.6)
		player.global_position = Vector3(float(sh[1]), w.height(float(sh[1]), 40.0) + float(sh[2]), 40.0)
		player.velocity = Vector3.ZERO
		cam.snap(-PI * 0.5, -0.12, 9.0)
		await _wait(0.5)
		print("[loop] %s：主角 x=%.0f 区域 %s 脚下 %.1f 地块 %d 色块 %d" % [sh[0], player.global_position.x, RaidData.REGIONS[int(rd.region)]["name"],
				w.height(player.global_position.x, player.global_position.z), w.chunk_count(), w.far_count()])
		await _shot(RAID + "loop_" + str(sh[0]))
	# 3 在地上从东海岸一直往东走过接缝
	player.force_ground()
	await _raid_goto(Vector2(H - 70.0, 40.0), -PI * 0.5)
	await _wait(0.6)
	cam.snap(-PI * 0.5, -0.18, 9.0)
	var x0 := player.global_position.x
	var stuck := 0.0
	var px := x0
	_hx_fire("move_forward", true)
	var trace := ""
	for i in 28:
		await _wait(0.5)
		if player.global_position.x - px < 0.5:
			stuck += 0.5
		px = player.global_position.x
		trace += " %.0f/%.1f" % [px, player.global_position.y]
	print("[loop] 走的过程（每半秒 x/y）：%s 状态 %d 速度 %.1f" % [trace, int(player.st), player.velocity.length()])
	_hx_fire("move_forward", false)
	print("[loop] 地面按住「前」走 14 秒：x 从 %.0f 到 %.0f（接缝在 %.0f），原地不动的时间 %.1f 秒（应为 0），脚下 %.1f" % [x0, player.global_position.x, H, stuck,
			w.height(player.global_position.x, player.global_position.z)])
	# 4 绕出去一整圈：回到出生点的像
	await _raid_goto(Vector2(L, 0.0), 0.0)
	await _wait(1.2)
	var p := player.global_position
	var ne: Dictionary = rd.nearest_extract()
	var bd := 1.0e9
	for b: Dictionary in rd._bosses:
		bd = minf(bd, (b["mark"] as Node3D).global_position.distance_to(p))
	print("[loop] 绕一整圈回到出生点（x=%.0f）：脚下 %.1f（原点处 %.1f）；最近的传送阵 %.0f 米、最近的巢穴标记 %.0f 米（都该是几百米，不是三千多）；石碑离主角 %.0f 米" % [p.x,
			w.height(p.x, p.z), w.height(0.0, 0.0), float(ne.get("dist", -1.0)), bd, level._stele.global_position.distance_to(p)])
	await _shot(RAID + "loop_5_home")


## `-- --raid-shot --raid-q [--touch]`：飞剑阵（Q）在大世界里出不出剑。
## 筑基 / 元婴 / 大乘各一轮：身边摆 6 只小怪，按一下 Q，看 6 秒里飞剑打掉多少血、死了几只、灵力扣了多少（raid_q_<境界>）；
## 再放一个没翻脸的游荡修士在旁边开一次剑阵，看飞剑有没有去招惹他；触屏档另外看「阵」按钮什么时候浮出来、什么时候收起。
func _run_raid_q(rd: Variant) -> void:
	rd._credits = -100000.0      # 导演不再刷怪
	await _raid_goto(Vector2(-46.0, 38.0), 0.0)
	await _wait(1.0)
	var clear := func() -> void:
		for m: Variant in rd._mobs.duplicate():
			if is_instance_valid(m):
				m.queue_free()
		rd._mobs.clear()
	var btn := func() -> String:
		if touch == null:
			return "（不是触屏档）"
		for b: Dictionary in touch.BUTTONS:
			if str(b["id"]) == "summon":
				return "显示" if touch._btn_on(b) else "收起"
		return "没有这个按钮"
	var defs: Array = RaidData.REGIONS[0]["mobs"]
	clear.call()
	await _wait(0.6)
	print("[q] 身边没有敌人、剑阵没开：「阵」按钮 %s" % btn.call())
	for ri: int in [1, 3, 7]:
		clear.call()
		swords.dismiss_all()
		player.set_realm(ri, false)
		await _wait(0.5)
		player.mp = player.mp_max()
		var made: Array = []
		for i in 6:
			var a := TAU * float(i) / 6.0
			var q: Vector3 = player.global_position + Vector3(cos(a), 0.0, sin(a)) * (7.0 + 2.0 * float(i % 3))
			q.y = level.ground(q.x, q.z)
			var m: Node3D = rd._spawn_mob(int(defs[i % defs.size()]), 0, q, false, 1, 4.0)
			rd._mobs.append(m)
			made.append(m)
		await _wait(0.6)
		var hp0 := 0.0
		for m: Variant in made:
			hp0 += float(m.hp)
		var mp0: float = player.mp
		var b0: String = btn.call()
		await _hx_tap("summon", 1, 0.2)
		await _wait(1.6)
		var n_sw: int = swords.swords.size()
		var on: bool = swords.active
		await _wait(1.2)
		await _shot(RAID + "q_%d" % ri)
		await _wait(3.0)
		var hp1 := 0.0
		var dead := 0
		for m: Variant in made:
			if is_instance_valid(m) and m.is_alive():
				hp1 += float(m.hp)
			else:
				dead += 1
		print("[q] %s：按 Q 后剑阵开着=%s 飞剑 %d 柄；6 秒里 6 只小怪掉血 %.0f / %.0f，死了 %d 只；灵力 %.0f → %.0f；「阵」按钮 按之前 %s / 开着 %s" % [
				player.realm["name"], on, n_sw, hp0 - hp1, hp0, dead, mp0, player.mp, b0, btn.call()])
	# 怪清掉、剑阵还开着：按钮要留着（好收起）；收起后按钮也收
	clear.call()
	await _wait(0.6)
	var b_on: String = btn.call()
	swords.dismiss_all()
	await _wait(0.6)
	var near_txt := ""
	for n: Node in get_tree().get_nodes_in_group("air_foes"):
		var n3 := n as Node3D
		if n3 != null and n3.global_position.distance_to(player.global_position) < 42.0:
			near_txt += " %s@%.0fm" % [str(n3.get("display_name")), n3.global_position.distance_to(player.global_position)]
	print("[q] 怪清光后：剑阵开着时「阵」按钮 %s，收起剑阵后 %s（42 米内还在索敌名单里的：%s）" % [b_on, btn.call(), near_txt if near_txt != "" else " 无"])
	# 没翻脸的游荡修士：飞剑不该主动打他
	player.set_realm(3, false)
	await _wait(0.4)
	player.mp = player.mp_max()
	var rp: Vector3 = player.global_position + Vector3(8.0, 0.0, -3.0)
	rp.y = level.ground(rp.x, rp.z) + 0.1
	var rv: Node3D = rd.spawn_rival(rp, false)
	await _wait(0.6)
	rv.process_mode = Node.PROCESS_MODE_DISABLED      # 定在原地（不然他自己飘出剑阵的范围，测不出什么）
	var rhp: float = rv.hp
	await _hx_tap("summon", 1, 0.2)
	await _wait(4.0)
	print("[q] 没翻脸的游荡修士在 %.0f 米外：开剑阵 4 秒后他掉血 %.0f，翻脸=%s（应为 0 / false）" % [
			rv.global_position.distance_to(player.global_position), rhp - float(rv.hp), rv.hostile])
	swords.dismiss_all()
	await _wait(0.3)


## `-- --raid-shot --raid-light [--touch] [区域序号…]`：光照 / 可读性定妆（不给序号就只拍两个暗区：2 血色禁地、4 坠魔谷）。
## 每个区域在主路旁挑几个地面机位（朝外走迎着日头、回头背着日头、山影里、巢穴前），按实战镜头拍：
##   raid_lt<区><机位>：面前摆六只普通小怪（没有精英的勾边和法阵）；raid_lt<区><机位>e：再加两只精英和 Boss
## 打印每张图的亮度统计，和小怪的辨识度：怪身上的像素和藏起怪之后同一处背景的平均色差（越大越好认；小于 0.1 基本就是糊成一片）
func _run_raid_light(rd: Variant) -> void:
	var w = level.world
	var regs: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.is_valid_int():
			regs.append(int(a))
	if regs.is_empty():
		regs = [2, 4]
	rd._credits = -100000.0      # 导演不再刷怪
	for ri: int in regs:
		var d: Vector2 = RaidData.REGIONS[ri]["dir"] if ri > 0 else Vector2(0.6, 0.8)
		var side2 := Vector2(-d.y, d.x)
		var out_yaw := atan2(-d.x, -d.y)
		var sun: Vector3 = RaidData.sun_to(ri)
		var sun_yaw := atan2(-sun.x, -sun.z)
		var base := 780.0 if ri > 0 else 150.0
		var spots := [["a_out", d * (base - 110.0) + side2 * 16.0, out_yaw], ["b_back", d * base - side2 * 18.0, out_yaw + PI],
				["c_sun", d * (base + 60.0) + side2 * 30.0, sun_yaw], ["d_lair", d * (980.0 if ri > 0 else 260.0) + side2 * 8.0, out_yaw]]
		# 山影里：在主路两侧找一处被挡住日光、前面十来米也都在影子里的平地，迎着日头看（逆光 + 阴影，最不好认的情况）
		var found := false
		for step in range(0, 40):
			if found:
				break
			for sgn: float in [1.0, -1.0]:
				var q := d * (base - 60.0 + float(step) * 6.0) + side2 * sgn * (24.0 + float(step % 5) * 9.0)
				var hq: float = w.height(q.x, q.y)
				var f2 := Vector2(sun.x, sun.z).normalized()
				var q2 := q + f2 * 10.0
				if hq < 2.0 or absf(w.height(q2.x, q2.y) - hq) > 1.0:
					continue
				if w._sun_blocked(q.x, hq, q.y, ri) and w._sun_blocked(q2.x, hq, q2.y, ri):
					spots.append(["s_shade", q, sun_yaw])
					found = true
					break
		for sp: Array in spots:
			var at: Vector2 = sp[1]
			var yaw := float(sp[2])
			player.set_realm(1, false)
			await _raid_goto(at, yaw)
			for m: Variant in rd._mobs.duplicate():
				if is_instance_valid(m):
					m.queue_free()
			rd._mobs.clear()
			await _wait(0.3)
			var p := player.global_position
			var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
			var rt := Basis(Vector3.UP, yaw) * Vector3.RIGHT
			var defs: Array = RaidData.REGIONS[ri]["mobs"]
			var lv: int = rd.enemy_level(ri)
			var made: Array = []
			var slots := [[0, -6.0, 8.0], [1, -2.0, 7.0], [0, 2.5, 9.0], [1, 6.5, 8.0], [0, -4.0, 16.0], [1, 4.5, 17.0]]
			for sl: Array in slots:
				var q3 := p + rt * float(sl[1]) + fwd * float(sl[2])
				q3.y = level.ground(q3.x, q3.z)
				var m: Node3D = rd._spawn_mob(int(defs[int(sl[0])]), ri, q3, false, lv)
				m.set_process(false)
				m.rotation.y = yaw + PI * 0.75
				if m._float:
					m.global_position.y += 1.6
				made.append(m)
			cam.snap(yaw, -0.2, 8.5)
			await _wait(2.4)
			for m: Variant in made:
				m.call("_tick_edge")       # 摆拍的怪停了每帧更新，区域的轮廓光手动刷一下
			await _wait(0.1)
			var tag := RAID + "lt%d%s" % [ri, sp[0]]
			await _shot(tag)
			await RenderingServer.frame_post_draw
			var img_a := get_viewport().get_texture().get_image()
			rd._mob_root.visible = false
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img_b := get_viewport().get_texture().get_image()
			rd._mob_root.visible = true
			# 怪身上的像素：两张图里差得出来的那些；辨识度 = 这些像素上的平均色差
			var sa := img_a.duplicate() as Image
			var sb := img_b.duplicate() as Image
			sa.resize(320, 180, Image.INTERPOLATE_BILINEAR)
			sb.resize(320, 180, Image.INTERPOLATE_BILINEAR)
			var n_px := 0
			var diff := 0.0
			var weak := 0
			for y in 180:
				for x in 320:
					var ca := sa.get_pixel(x, y)
					var cb := sb.get_pixel(x, y)
					var dd := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
					if dd > 0.012:
						n_px += 1
						diff += dd
						if dd < 0.08:
							weak += 1
			var ls := _luma_stats(img_b)
			print("[light] %s %s：平均亮度 %.3f 下半屏 %.3f 近乎全黑 %.1f%% 很暗 %.1f%% ｜ 小怪 %d 像素，和背景的平均色差 %.3f，其中几乎融进背景的 %.0f%% ｜ 环境光 %.2f 主光 %.2f 影子浓度 %.2f" % [
					RaidData.REGIONS[ri]["name"], sp[0], ls[0], ls[1], float(ls[2]) * 100.0, float(ls[3]) * 100.0, n_px, diff / maxf(float(n_px), 1.0),
					100.0 * float(weak) / maxf(float(n_px), 1.0), level.env.ambient_light_energy, level.sun.light_energy, level.sun.shadow_opacity])
			# 再加精英和 Boss 拍一张
			for sl2: Array in [[0, -9.0, 12.0, true], [1, 9.0, 12.0, true], [-1, 0.0, 24.0, false]]:
				var q4 := p + rt * float(sl2[1]) + fwd * float(sl2[2])
				q4.y = level.ground(q4.x, q4.z)
				var di := int(RaidData.REGIONS[ri]["boss"]) if int(sl2[0]) < 0 else int(defs[int(sl2[0])])
				var m2: Node3D = rd._spawn_mob(di, ri, q4, bool(sl2[3]), lv)
				m2.set_process(false)
				m2.rotation.y = yaw + PI
				if m2._float:
					m2.global_position.y += 2.0
				made.append(m2)
			await _wait(0.8)
			for m: Variant in made:
				m.call("_tick_edge")
			await _wait(0.1)
			await _shot(tag + "e")
			await _wait(0.3)
			await _raid_fps("光照 %s %s" % [RaidData.REGIONS[ri]["name"], sp[0]])
			if OS.get_cmdline_user_args().has("--light-diag") and str(sp[0]) == "d_lair":
				await _light_diag(rd)
			for m: Variant in made:
				if is_instance_valid(m):
					m.queue_free()
			rd._mobs.clear()


## `-- --raid-shot --raid-quake [--touch]`：小地图 + 斗法地形破坏。
##   · 小地图：出生点拍一张（raid_95_map），点一下切到远景再拍（raid_95_map_far）
##   · 筑基时砸地：不该留坑；化神时砸地 / 连炸一串：留坑，量这段时间的帧率、最长帧、每批改表耗时、重建了多少地块
##   · 高强度：2 秒里在主角周围炸 40 下（远超正常斗法），看限流后帧率掉多少（raid_96_craters / raid_97_storm）
func _run_raid_quake(rd: Variant) -> void:
	var w = level.world
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	await _raid_goto(Vector2(-46.0, 38.0), 0.0)
	await _wait(1.5)
	await _shot(RAID + "95_map")
	rd.hud.minimap._range_i = 1
	await _wait(1.2)
	await _shot(RAID + "95_map_far")
	rd.hud.minimap._range_i = 0
	var p := player.global_position
	var fwd := Vector3(0.0, 0.0, -1.0)
	# 筑基：不留坑
	player.set_realm(1, false)
	var at0 := p + fwd * 10.0
	at0.y = level.ground(at0.x, at0.z)
	var h0: float = w.height(at0.x, at0.z)
	Vfx.crater(at0, 1.2)
	await _wait(1.2)
	print("[quake] 筑基砸地：地面 %.1f -> %.1f（应不变），坑 %d 个" % [h0, w.height(at0.x, at0.z), level.blast_n])
	# 化神：留坑
	player.set_realm(4, false)
	await _raid_fps("破坏前")
	var b0: int = w.built
	Vfx.crater(at0, 1.2)
	await _wait(0.15)
	var t0 := Time.get_ticks_msec()
	await _wait_until(func() -> bool: return w.height(at0.x, at0.z) < h0 - 0.5 and w.rebuilding() == 0, 4.0)
	print("[quake] 化神砸地：地面 %.1f -> %.1f，从爆炸到地块重建完 %d ms，改表 %.2f ms，重建地块 %d 个，破坏表 %d 格" % [h0, w.height(at0.x, at0.z),
			Time.get_ticks_msec() - t0 + 150, level.blast_ms, w.built - b0, w.dug_table().size()])
	# 正常斗法的强度：每 0.4 秒一下，打 6 秒
	level.worst_frame_ms = 0.0
	var n0 := Engine.get_frames_drawn()
	var t1 := Time.get_ticks_msec()
	b0 = w.built
	var c0: int = level.blast_n
	for i in 15:
		var a := float(i) * 1.7
		var q := p + Vector3(cos(a), 0.0, sin(a)) * (8.0 + 3.0 * float(i % 4))
		q.y = level.ground(q.x, q.z)
		Vfx.crater(q, 1.0)
		await _wait(0.4)
	var fps := float(Engine.get_frames_drawn() - n0) * 1000.0 / float(Time.get_ticks_msec() - t1)
	print("[quake] 斗法强度（6 秒 15 下）：帧率 %.0f 最长帧 %.0fms 留坑 %d 个 重建地块 %d 次 改表 %.2f ms" % [fps, level.worst_frame_ms, level.blast_n - c0,
			w.built - b0, level.blast_ms])
	cam.snap(0.0, -0.55, 16.0)
	await _wait(1.0)
	await _shot(RAID + "96_craters")
	# 高强度：2 秒 40 下（先等截图存盘的那一长帧过去再开始计）
	await _wait(0.3)
	level.worst_frame_ms = 0.0
	n0 = Engine.get_frames_drawn()
	t1 = Time.get_ticks_msec()
	b0 = w.built
	c0 = level.blast_n
	var asked := 0
	for i in 40:
		var a := float(i) * 2.4
		var q := p + Vector3(cos(a), 0.0, sin(a)) * (6.0 + float(i % 7) * 4.0)
		q.y = level.ground(q.x, q.z)
		asked += 1 if Vfx.quake(q, 3.0 + float(i % 3)) else 0
		await _wait(0.05)
	await _wait(2.0)
	fps = float(Engine.get_frames_drawn() - n0) * 1000.0 / float(Time.get_ticks_msec() - t1)
	print("[quake] 高强度（2 秒 40 下，之后再等 2 秒）：帧率 %.0f 最长帧 %.0fms 接下 %d 下 留坑 %d 个 重建地块 %d 次 破坏表 %d 格" % [fps, level.worst_frame_ms, asked,
			level.blast_n - c0, w.built - b0, w.dug_table().size()])
	await _shot(RAID + "97_storm")
	await _raid_fps("破坏后")
	# 走进坑里：脚踩得到坑底
	player.global_position = Vector3(at0.x, w.height(at0.x, at0.z) + 0.2, at0.z)
	cam.snap(0.6, -0.3, 7.0)
	await _wait(0.8)
	await _shot(RAID + "98_in_crater")
	print("[quake] 站进坑里：主角高度 %.1f 坑底 %.1f 状态 %s" % [player.global_position.y, w.height(at0.x, at0.z), "地面" if player.st == Player.St.GROUND else "非地面"])


## `-- --raid-shot --raid-zoo`：怪物 / 掉落定妆。每个区域把两种小怪、两种精英、Boss 排在主角面前拍一张站姿（raid_8<n>_zoo），
## 放开让它们扑上来拍一张（raid_8<n>_zoo_fight），打死小怪拍尸体和掉落（raid_8<n>_zoo_dead）；最后把各品阶的掉落和三种箱子排开拍（raid_89_drops）。
func _run_raid_zoo(rd: Variant) -> void:
	# 掉落物：三行（法器 / 丹药 / 材料）× 五个品阶，后面一排三种箱子
	await _raid_goto(Vector2(-46.0, 38.0), 0.0)
	for m: Variant in rd._mobs.duplicate():
		if is_instance_valid(m):
			m.queue_free()
	rd._mobs.clear()
	var o := player.global_position
	var rng := RandomNumberGenerator.new()
	for t in 5:
		var x := (float(t) - 2.0) * 1.6
		for row in 3:
			var it: Dictionary = RaidData.make_gear(t, rng) if row == 0 else (RaidData.make_herb(t) if row == 1 else RaidData.make_mat(t))
			var q := o + Vector3(x, 0.0, -4.0 - 1.6 * float(row))
			q.y = level.ground(q.x, q.z)
			rd._drop_item(q, it, 999.0)
	var chests := [["啸月狼王 的遗藏", 4, -5.0], ["精英的遗物", 2, 0.0], ["韩立 的储物袋", 3, 5.0]]
	for c: Array in chests:
		var q := o + Vector3(float(c[2]), 0.0, -10.5)
		q.y = level.ground(q.x, q.z)
		rd._drop_chest(q, [RaidData.make_gear(int(c[1]), rng), RaidData.make_herb(1)], str(c[0]))
	cam.snap(0.0, -0.32, 6.5)
	await _wait(1.0)
	await _shot(RAID + "89_drops")
	print("[raid] 掉落定妆：地面掉落 %d" % rd._pickups.size())
	for pk: Variant in rd._pickups.duplicate():
		if is_instance_valid(pk):
			pk.queue_free()
	rd._pickups.clear()
	for i in 5:
		var d: Vector2 = RaidData.REGIONS[i]["dir"]
		var at := d.rotated(0.18) * 900.0 if i > 0 else Vector2(-46.0, 38.0)
		var yaw := atan2(-d.x, -d.y) if i > 0 else 0.0
		await _raid_goto(at, yaw)
		for m: Variant in rd._mobs.duplicate():
			if is_instance_valid(m):
				m.queue_free()
		rd._mobs.clear()
		await _wait(0.3)
		var p := player.global_position
		var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var side := Basis(Vector3.UP, yaw) * Vector3.RIGHT
		var defs: Array = RaidData.REGIONS[i]["mobs"]
		var lv: int = rd.enemy_level(i)
		var made: Array = []
		var slots := [[int(defs[0]), false, -7.5, 9.0], [int(defs[1]), false, -3.0, 8.0], [int(defs[0]), true, 2.5, 9.0],
				[int(defs[1]), true, 7.5, 8.0], [int(RaidData.REGIONS[i]["boss"]), false, 0.0, 24.0]]
		for sl: Array in slots:
			var q := p + side * float(sl[2]) + fwd * float(sl[3])
			q.y = level.ground(q.x, q.z)
			var m: Node3D = rd._spawn_mob(int(sl[0]), i, q, bool(sl[1]), lv)
			m.set_process(false)
			m.rotation.y = yaw + PI
			if m._float:
				m.global_position.y += 2.2
			made.append(m)
		cam.snap(yaw, -0.1, 7.0)
		await _wait(1.2)
		await _shot(RAID + "8%d_zoo" % i)
		var names: Array = []
		for m: Variant in made:
			names.append("%s(%s 高 %.1fm)" % [m.display_name, "模型" if m._anim != null else "方块", m.top_y()])
		print("[raid] 定妆 %s：%s" % [RaidData.REGIONS[i]["name"], " ".join(names)])
		for m: Variant in made:
			if is_instance_valid(m):
				m.set_process(true)
				m._facing = yaw + PI
				m.alert()
		await _wait(1.5)
		await _shot(RAID + "8%d_zoo_fight" % i)
		for m: Variant in made:
			if is_instance_valid(m) and not m.boss:
				m.receive_hit(player, {"dmg": 9999999.0, "dir": fwd})
		await _wait(0.7)
		await _shot(RAID + "8%d_zoo_dead" % i)
		await _raid_fps("定妆 %s（Boss + 尸体）" % RaidData.REGIONS[i]["name"])
		for m: Variant in made:
			if is_instance_valid(m):
				m.queue_free()
		for pk: Variant in rd._pickups.duplicate():
			if is_instance_valid(pk):
				pk.queue_free()
		rd._pickups.clear()


func _run_raid_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	await _wait(1.0)
	player.set_realm(4, false)
	if OS.get_cmdline_user_args().has("--raid-econ"):
		# 搜打撤三档改造（洞府 / 法宝 / 搜点 / 撤离时间线）的自检，流程在 raid_selftest.gd
		await preload("res://scripts/raid_selftest.gd").run(self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-match"):
		# 一键匹配（四人队，没有真人 → 三个 AI 道友补位）：进图后看它们跟不跟、打不打怪、主角飞远了追不追得上
		level_ui.team_size = 4
		level_ui.mode = "match"
		await _enter_level("meadow")
		var rm = level.raid
		_raid_immortal()
		await _wait(5.0)
		cam.snap(0.0, -0.25, 9.0)
		await _wait(0.3)
		await _shot(RAID + "90_allies")
		var hits := 0
		for f: Variant in rm._allies:
			hits += 1 if f.air_hit(player, {"dmg": 50.0, "dir": Vector3.FORWARD}) == -1 else 0
		print("[match] 进图 5 秒：联机=%s 房主=%s AI 队友 %d 个（应为 3）在索敌分组里的 %d 个，打队友返回 -1 的 %d 个" % [net.active, net.is_host, rm.ally_count(),
				rm._allies.filter(func(f: Variant) -> bool: return f.is_in_group("air_foes")).size(), hits])
		var k0: int = rm.kills
		await _wait(14.0)
		if not is_instance_valid(rm):
			print("[match] 房间关了（房主退出），自检到此为止")
			get_tree().quit()
			return
		var busy := 0
		var lines: Array = []
		for f: Variant in rm._allies:
			busy += 1 if f._prey != null else 0
			lines.append("%s Lv.%d 距主角 %dm%s" % [f.display_name, f.lv, int(f.global_position.distance_to(player.global_position)), " 打怪中" if f._prey != null else ""])
		await _shot(RAID + "91_allies_fight")
		print("[match] 原地 14 秒（主角没出手）：击杀 %d -> %d，正在打怪的队友 %d 个：%s" % [k0, rm.kills, busy, " | ".join(lines)])
		player.global_position += Vector3(260.0, 0.0, 0.0)
		player.global_position.y = level.ground(player.global_position.x, player.global_position.z) + 0.2
		await _wait(2.0)
		var far := 0.0
		for f: Variant in rm._allies:
			far = maxf(far, f.global_position.distance_to(player.global_position))
		await _shot(RAID + "92_allies_follow")
		print("[match] 主角瞬移出 260 米后 2 秒：最远的队友离主角 %dm" % int(far))
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-hitch"):
		player.set_realm(0, false)
		_hx_on = true
		if _warm:
			_hx_tag = "开机预热"
			await _boot_warm()
			print("[hx] 开机预热完：最长帧 %dms，用时 %dms" % [int(_hx_worst), Warm.last_ms])
		_hx_tag = "进图"
		await _enter_level("meadow")
		_raid_immortal()
		await _run_raid_hitch(level.raid)
		get_tree().quit()
		return
	await _enter_level("meadow")
	var rd = level.raid
	await _wait(1.0)
	await _shot(RAID + "00_spawn")
	await _raid_fps("出生点")
	rd._mob_root.visible = false
	await _raid_fps("出生点（藏起怪和修士，仅场景）")
	rd._mob_root.visible = true

	_raid_immortal()
	if OS.get_cmdline_user_args().has("--raid-zoo"):
		await _run_raid_zoo(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-yuanying"):
		rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
		await _raid_goto(Vector2(150.0, 130.0), 0.0)
		await _wait(1.0)
		if OS.get_cmdline_user_args().has("--yy-trib"):
			# 真实流程：结丹 → 起元婴雷劫（自动点击）→ 雷劫收尾接结婴过场 → 解冻怪物、交还界面和操作
			player.set_realm(2, false)
			rd._mob_root.process_mode = Node.PROCESS_MODE_INHERIT
			await _wait(0.5)
			rd.gm_tribulation(3)
			await _wait_until(func() -> bool: return rd.trib_active(), 4.0)
			if rd.trib_active():
				rd._trib.demo_auto = 1.0
			await _run_yuanying_demo(RAID + "t_", true)
			await _wait(0.5)
			print("[yy] 雷劫 + 过场之后：雷劫状态已清=%s 怪物恢复=%s 界面恢复=%s 等级 Lv.%d" % [not rd._in_trib, rd._mob_root.process_mode == Node.PROCESS_MODE_INHERIT, rd.hud.visible, rd.lv])
			get_tree().quit()
			return
		await _run_yuanying_demo(RAID)
		return
	if OS.get_cmdline_user_args().has("--raid-walk"):
		# 诊断：从出生点朝四个方向各走 4 秒，每半秒打印位置 / 脚下和前方的地面高度 / 速度
		rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
		cam.focus_yaw = false     # 近战镜头会自动转向附近的敌人，走直线测试时关掉
		for yw: float in [level.spawn_yaw(), level.spawn_yaw() + PI * 0.5]:
			await _raid_goto(Vector2.ZERO, yw)
			await _wait(0.5)
			Input.action_press("move_forward")
			for i in 8:
				await _wait(0.5)
				var pp := player.global_position
				var f := cam.flat_forward()
				print("[walk] 朝向 %.2f t=%.1f 位置 (%.1f, %.1f, %.1f) 脚下 %.1f 前方 2m %.1f 4m %.1f 速度 %.1f 状态 %d 着地 %s" % [yw, 0.5 * float(i + 1), pp.x, pp.y, pp.z,
						level.ground(pp.x, pp.z), level.ground(pp.x + f.x * 2.0, pp.z + f.z * 2.0), level.ground(pp.x + f.x * 4.0, pp.z + f.z * 4.0),
						player.velocity.length(), int(player.st), player.is_on_floor()])
			Input.action_release("move_forward")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-vista"):
		await _run_raid_vista(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-light"):
		await _run_raid_light(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--cel-shot"):
		await (load("res://scripts/cel/cel_shot.gd") as GDScript).run(self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-q"):
		await _run_raid_q(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-loop"):
		await _run_raid_loop(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-ai"):
		await _run_raid_ai(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--shenshi"):
		# 神识（2026-11-23）：点小地图起扫、逐境界的光波 / 光环 / 透视 / 描边截图、帧耗时，见 shenshi_selftest.gd
		await (load("res://scripts/shenshi_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-move"):
		# 地形移动自检（挖一条测试道：台阶 / 高墙 / 矮墙，炼气期走、跳、飞；加 --move-old 是改之前的逻辑），见 move_selftest.gd
		await (load("res://scripts/move_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-ally"):
		# AI 道友的行为自检（单机、两位 AI 道友；加 --ally-old 是老的贴身跟随，做对比），流程和指标在 ally_selftest.gd
		await (load("res://scripts/ally_selftest.gd") as GDScript).call("solo", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-z"):
		await _run_raid_z(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-pace"):
		# 「打怪升级」这条线的节奏模拟（自动打怪的假主角快进跑一整局），流程和假设在 raid_pace_test.gd
		await preload("res://scripts/raid_pace_test.gd").run(self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-quake"):
		await _run_raid_quake(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-vfxcost"):
		await _run_raid_vfxcost(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-surge"):
		await _run_raid_surge(rd)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-fight") or OS.get_cmdline_user_args().has("--raid-fly"):
		if OS.get_cmdline_user_args().has("--raid-fight"):
			await _run_raid_fight(rd)
		if OS.get_cmdline_user_args().has("--raid-fly"):
			await _run_raid_fly(rd)
		print("[fight] 渲染器 %s  3D 分辨率 %.2f  窗口 %s  留住的着色器组合 %d 种（看过 %d 个材质）" % [RenderingServer.get_current_rendering_method(), get_viewport().scaling_3d_scale, str(get_window().size), _keep.size(), keep_seen])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-terrain"):
		# 只测地形：外圈的起伏和远景雾 → 筑基走到高崖前自动升上去 → 化神飞进山体破开通道
		rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
		rd._mob_root.visible = false
		var w = level.world
		# 找一处高崖：沿北（黄枫谷）扫，找相邻 6 米内高差 ≥ 12 米的地方
		var cliff := Vector3.ZERO
		var found_c := false
		for zi in range(-520, -1300, -6):
			for xi in range(-240, 240, 12):
				var h0: float = w.height(float(xi), float(zi))
				var h1: float = w.height(float(xi), float(zi) - 8.0)
				var h2: float = w.height(float(xi), float(zi) - 30.0)
				if not found_c and h1 - h0 >= 6.0 and h2 - h0 >= 20.0:
					found_c = true
					cliff = Vector3(float(xi), h0, float(zi))
		var hi := 0.0
		for zi in range(-450, -1400, -10):
			for xi in range(-300, 300, 20):
				hi = maxf(hi, w.height(float(xi), float(zi)))
		print("[raid] 黄枫谷最高处 %.0f 米；找到高崖=%s 位置 %s" % [hi, found_c, cliff])
		await _raid_goto(Vector2(0.0, -700.0), 0.0, 0.0)
		player.toggle_flight()
		await _wait(1.0)
		player.global_position.y += 60.0
		cam.snap(0.3, -0.25, 12.0)
		await _wait(3.0)
		await _shot(RAID + "70_mountains")
		await _raid_fps("黄枫谷山地（高空）")
		player.force_ground()
		if found_c:
			# 筑基：朝崖壁走
			player.set_realm(1, false)
			await _raid_goto(Vector2(cliff.x, cliff.z + 6.0), 0.0)
			var y0 := player.global_position.y
			Input.action_press("move_forward")
			await _wait(1.2)
			await _shot(RAID + "71_climb")
			await _wait(3.0)
			Input.action_release("move_forward")
			print("[raid] 筑基朝高崖走 4.2 秒：高度 %.1f -> %.1f，往前走了 %.1f 米，状态 %s" % [y0, player.global_position.y,
					cliff.z + 6.0 - player.global_position.z, "地面" if player.st == Player.St.GROUND else "非地面"])
			# 化神：升空后朝山体里飞
			player.set_realm(4, false)
			await _raid_goto(Vector2(cliff.x, cliff.z + 14.0), 0.0)
			player.take_air()
			await _wait(1.0)
			var y1 := player.global_position.y
			var z1 := player.global_position.z
			Input.action_press("move_forward")
			await _wait(1.4)
			await _shot(RAID + "72_dig")
			await _wait(1.6)
			Input.action_release("move_forward")
			await _wait(0.8)
			cam.snap(PI, -0.35, 16.0)
			await _wait(1.0)
			await _shot(RAID + "73_trench")
			print("[raid] 化神飞进山体 3 秒：往前飞了 %.1f 米，高度 %.1f -> %.1f，破开 %d 格，仍在空战=%s" % [z1 - player.global_position.z, y1,
					player.global_position.y, level.dug_total, player.st == Player.St.AIR])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--raid-trib"):
		# 只测大世界里的雷劫：灌一大笔经验 → 小境界连升、卡在瓶颈 → 起雷劫（自动点击）→ 突破
		await _wait(3.0)
		# 2026-11-20 数值框架：修为按存档境界算、突破要破境丹 + 洞府灵石（起劫时扣）——自检存档对齐主角境界，塞一颗破境丹和够布阵的灵石
		var to_r: int = player.realm_idx + 1
		preload("res://scripts/raid_profile.gd").data()["realm"] = player.realm_idx
		preload("res://scripts/raid_profile.gd").data()["lingshi"] = preload("res://scripts/progression.gd").break_cost(to_r) + 1000
		rd._take(preload("res://scripts/raid_items.gd").key(to_r), true)
		var ls_a: int = preload("res://scripts/raid_profile.gd").lingshi()
		var lv_a: int = rd.lv
		# 2026-11-23 数值重构：修为单位按境界放大（化神一境 1.94 亿）、瓶颈照收会溢出结转——不再灌写死的 1e9（那会溢出一大截、渡劫后直接把下一境也灌满），
		# 按 Prog.xp_need 现算「正好到瓶颈」要多少
		var prog_t: GDScript = preload("res://scripts/progression.gd")
		var fill := -float(rd.xp)
		for l in range(int(rd.lv), int(prog_t.top_lv(player.realm_idx)) + 1):
			fill += float(prog_t.xp_need(l))
		rd.add_exp(maxf(fill, 0.0) + 1.0)
		print("[raid] 灌经验：Lv.%d -> Lv.%d 经验条 %d%% 待渡劫境界 %s" % [lv_a, rd.lv, int(rd.exp_ratio() * 100.0),
				Realm.LIST[rd._trib_to]["name"] if rd._trib_to >= 0 else "无"])
		await _wait_until(func() -> bool: return rd.trib_active(), 3.0)
		print("[raid] 起劫：雷劫在场=%s 布阵灵石 %d -> %d（应少 %d）" % [rd.trib_active(), ls_a, preload("res://scripts/raid_profile.gd").lingshi(),
				preload("res://scripts/progression.gd").break_cost(to_r)])
		if not rd.trib_active():
			get_tree().quit()
			return
		rd._trib.demo_auto = 1.0
		await _wait(1.6)
		await _shot(RAID + "60_trib_intro")
		await _wait(3.0)
		await _shot(RAID + "61_trib_play")
		print("[raid] 雷劫中：怪物定住=%s 界面隐藏=%s 主角停止处理=%s" % [rd._mob_root.process_mode == Node.PROCESS_MODE_DISABLED, not rd.hud.visible,
				player.process_mode == Node.PROCESS_MODE_DISABLED])
		await _wait_until(func() -> bool: return not rd._in_trib, 25.0)
		await _wait(0.6)
		await _shot(RAID + "62_trib_done")
		print("[raid] 雷劫后：Lv.%d %s期 经验条 %d%% 气血 %d 怪物恢复=%s 界面恢复=%s" % [rd.lv, player.realm["name"], int(rd.exp_ratio() * 100.0),
				int(player.melee.hp), rd._mob_root.process_mode == Node.PROCESS_MODE_INHERIT, rd.hud.visible])
		# 2026-11-20 数值框架：杀怪不再直接涨修为（也没有保底），只攒心得，撤离成功才结算
		print("[raid] 渡劫后：存档境界 %d 身上通往 %d 的破境丹 %d 颗（应为 0）；杀 1 级小怪的心得 %.1f（本局上限 %.0f，天道压制 %d 档）" % [
				preload("res://scripts/raid_profile.gd").realm(), to_r, 0 if rd._find_key(to_r).is_empty() else 1, rd.kill_exp(1, 1.0, rd.here_ri),
				rd.insight_cap(), rd.sup_gap])
		get_tree().quit()
		return
	# 0a. 上台阶：沿 +x 找高一格 / 高两格 / 高三格以上的相邻两格，各走过去一次（一二格该上去，三格该被挡住）
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	for want: int in [1, 2, 3]:
		var found := false
		for ix in range(8, 400):
			for iz in range(-30, 30, 3):
				var xa := float(ix) * 2.0 + 1.0
				var zc := float(iz) * 2.0 + 1.0
				var ha: float = level.ground(xa, zc)
				var hb: float = level.ground(xa + 2.0, zc)
				var dh := int(round(hb - ha))
				if not found and (dh == want or (want == 3 and dh >= 3)) and absf(level.ground(xa - 2.0, zc) - ha) < 0.1:
					found = true
					player.force_ground()
					player.velocity = Vector3.ZERO
					player.global_position = Vector3(xa - 1.5, ha + 0.05, zc)
					cam.snap(-PI * 0.5, -0.18, 9.0)
					await _wait(0.4)
					Input.action_press("move_forward")
					await _wait(0.6)
					Input.action_release("move_forward")
					await _wait(0.2)
					var pp := player.global_position
					print("[raid] 台阶高 %d 格：走之前 x=%.1f y=%.1f，走之后 x=%.1f y=%.1f（台阶在 x=%.1f，上面高度 %.1f）→ %s" % [dh, xa - 1.5, ha, pp.x, pp.y,
							xa + 1.0, hb, "上去了" if pp.y > ha + 0.5 else ("被挡住" if pp.x < xa + 1.2 else "没上去")])
			if found:
				break
	rd._mob_root.process_mode = Node.PROCESS_MODE_INHERIT
	if OS.get_cmdline_user_args().has("--raid-step"):
		get_tree().quit()
		return
	await _raid_goto(Vector2.ZERO, level.spawn_yaw())
	# 0. 走路上下台阶：朝一个方向走 6 秒，看高度有没有跟着地形变、有没有被一格高的台阶卡住
	var w0 := player.global_position
	var ups := 0
	var downs := 0
	var last_y := w0.y
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED   # 走路测试期间怪和修士先定住，免得被打断
	cam.focus_yaw = false     # 近战镜头会自动转向附近的敌人，主角跟着绕圈；走直线测试时关掉
	rd._mob_root.visible = false
	player.force_ground()
	await _wait(0.5)
	w0 = player.global_position
	last_y = w0.y
	Input.action_press("move_forward")
	for i in 60:
		await _wait(0.1)
		var dy := player.global_position.y - last_y
		if dy > 0.5:
			ups += 1
		elif dy < -0.5:
			downs += 1
		last_y = player.global_position.y
	Input.action_release("move_forward")
	rd._mob_root.process_mode = Node.PROCESS_MODE_INHERIT
	rd._mob_root.visible = true
	var w1 := player.global_position
	print("[raid] 走 6 秒：水平走了 %.1fm 上台阶 %d 次 下台阶 %d 次 脚下差 %.2f 着地=%s 状态=%s" % [Vector2(w1.x - w0.x, w1.z - w0.z).length(), ups, downs,
			w1.y - level.ground(w1.x, w1.z), player.is_on_floor(), "地面" if player.st == Player.St.GROUND else "非地面"])
	await _shot(RAID + "00b_walk")
	# 掉头走回去（来时下坡，回去就是上台阶）
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	cam.snap(level.spawn_yaw() + PI, -0.18, 9.0)
	ups = 0
	last_y = player.global_position.y
	var w2 := player.global_position
	Input.action_press("move_forward")
	for i in 60:
		await _wait(0.1)
		if player.global_position.y - last_y > 0.5:
			ups += 1
		last_y = player.global_position.y
	Input.action_release("move_forward")
	rd._mob_root.process_mode = Node.PROCESS_MODE_INHERIT
	var w3 := player.global_position
	print("[raid] 掉头走 6 秒：水平走了 %.1fm 上台阶 %d 次 高度 %.1f -> %.1f 脚下差 %.2f 状态=%s" % [Vector2(w3.x - w2.x, w3.z - w2.z).length(), ups, w2.y, w3.y,
			w3.y - level.ground(w3.x, w3.z), "地面" if player.st == Player.St.GROUND else "非地面"])
	# 1. 什么都不做站 8 秒：怪和修士应该自己冒出来、打起来
	player.melee.hp = 100.0
	await _wait(8.0)
	_raid_census("原地等 8 秒后")
	await _shot(RAID + "01_alive")
	player.toggle_flight()
	await _wait(1.0)
	player.global_position.y += 22.0
	cam.snap(level.spawn_yaw() + 0.6, -0.45, 14.0)
	await _wait(1.0)
	await _shot(RAID + "02_wide")
	player.force_ground()

	# 2. 找最近的一只小怪：空战连击打它，看等级换算后的伤害，再清场捡掉落
	var mob: Variant = null
	for m: Variant in rd._mobs:
		if is_instance_valid(m) and not m.boss and (mob == null or m.global_position.distance_to(player.global_position) < mob.global_position.distance_to(player.global_position)):
			mob = m
	if mob != null and is_instance_valid(mob):
		var mp: Vector3 = mob.global_position
		await _raid_goto(Vector2(mp.x, mp.z + 6.0), 0.0)
		await _wait(0.6)
		await _shot(RAID + "03_mob")
		player.take_air()
		await _wait(0.7)
		var hp0: float = mob.hp if is_instance_valid(mob) else 0.0
		for i in 5:
			if not is_instance_valid(mob):
				break
			player.air.press_attack()
			await _wait(0.32)
		await _shot(RAID + "04_mob_fight")
		print("[raid] 空战连击打 %s：血 %d -> %s（主角 Lv.%d）" % [mob.display_name if is_instance_valid(mob) else "小怪", int(hp0),
				str(int(mob.hp)) if is_instance_valid(mob) else "已击杀", rd.lv])
	var lv0: int = rd.lv
	for m: Variant in rd._mobs.duplicate():
		if is_instance_valid(m):
			m.receive_hit(player, {"dmg": 99999.0, "dir": Vector3.FORWARD})
	await _wait(0.4)
	print("[raid] 清怪后：击杀 %d 地面掉落 %d 修为 Lv.%d -> Lv.%d（%d%%）主角气血 %d" % [rd.kills, rd._pickups.size(), lv0, rd.lv,
			int(rd.exp_ratio() * 100.0), int(player.melee.hp)])
	var loot_shot := false
	for pk: Variant in rd._pickups.duplicate():
		if is_instance_valid(pk):
			player.force_ground()
			player.global_position = pk.global_position + Vector3(0.6, 0.1, 0.0)
			await _wait(0.5)
			if not loot_shot:
				loot_shot = true
				await _shot(RAID + "22_loot_panel")      # 2026-11-20 起掉落不自动拾取：走近出拾取面板
			if not is_instance_valid(pk):
				continue      # 等的这 0.5 秒里被别的拾取流程收走了（自检偶发卡在这里，2026-12-08）
			rd.pick_up(pk, -1)
			await _wait(0.2)
	print("[raid] 拾取后：背包 %d 件 价值 %d" % [rd.bag.size(), rd.bag_value()])

	cam.focus_yaw = true
	# 3. 四个区域各看一眼（风格、帧率、有没有怪和修士）
	for i in range(1, 5):
		var d: Vector2 = RaidData.REGIONS[i]["dir"]
		player.melee.hp = 100.0
		await _raid_goto(d.rotated(0.18) * 900.0, atan2(-d.x, -d.y))
		await _wait(6.0)
		_raid_census(str(RaidData.REGIONS[i]["name"]))
		await _shot(RAID + "1%d_region" % i)
		player.toggle_flight()
		await _wait(1.0)
		player.global_position.y += 16.0
		Input.action_press("move_forward")
		await _raid_fps("%s 飞行" % RaidData.REGIONS[i]["name"])
		Input.action_release("move_forward")
		await _shot(RAID + "1%d_region_fly" % i)
		player.force_ground()

	# 4. 巢穴 Boss：血色禁地的墨蛟
	player.melee.hp = 100.0
	if not is_instance_valid(rd):      # 2026-11-24 P_fix：演示角色在前面陨落、这一局已结算（管理器已释放）：后半段没法接着测，收尾退出（以前在这里报错卡住）
		print("[raid] 演示角色陨落、局已结算：后半段（Boss / 修士 / 背包 / 撤离）跳过")
		await _wait_until(func() -> bool: return level == null, 10.0)
		await _wait(1.0)
		print("[raid] 回到大厅=%s" % (level == null))
		get_tree().quit()
		return
	var bpos: Vector3 = rd._bosses[2]["pos"]
	await _raid_goto(Vector2(bpos.x - 24.0, bpos.z), -PI * 0.5)
	await _wait(2.0)
	await _shot(RAID + "20_boss")
	var boss: Node3D = rd._bosses[2]["node"]
	print("[raid] 巢穴 Boss：%s 血 %d 状态 %s" % [("%s Lv.%d" % [boss.display_name, boss.lv]) if is_instance_valid(boss) else "未生成",
			int(boss.hp) if is_instance_valid(boss) else 0, boss.state_name() if is_instance_valid(boss) else ""])
	await _wait(3.0)
	await _shot(RAID + "21_boss_attack")
	print("[raid] 挨 Boss 打 3 秒后：主角气血 %d" % int(player.melee.hp))
	var c0: float = rd.coeff()
	if is_instance_valid(boss):
		boss.receive_hit(player, {"dmg": 9999999.0, "dir": Vector3.RIGHT})
	await _wait(0.6)
	await _shot(RAID + "22_boss_chest")
	print("[raid] 击败巢穴 Boss：难度系数 %.2f -> %.2f，主角 Lv.%d %s期" % [c0, rd.coeff(), rd.lv, player.realm["name"]])

	# 5. 天地异动：游荡 Boss 找上门
	player.melee.hp = 100.0
	var ev: Node3D = rd.boss_event()
	await _wait(2.5)
	await _shot(RAID + "23_boss_event")
	if is_instance_valid(ev):
		print("[raid] 游荡 Boss：%s Lv.%d 血 %d 距离 %dm" % [ev.display_name, ev.lv, int(ev.hp), int(ev.global_position.distance_to(player.global_position))])
		ev.receive_hit(player, {"dmg": 9999999.0, "dir": Vector3.RIGHT})
	await _wait(0.5)

	# 6. 其他修士：回草原，看他们自己刷怪；再击败一个开箱
	player.melee.hp = 100.0
	await _raid_goto(Vector2(120.0, 60.0), 0.0)
	await _wait(12.0)
	_raid_census("草原等 12 秒后")
	var rv: Variant = null
	for f: Variant in rd._rivals:
		if is_instance_valid(f) and (rv == null or (f._prey != null and rv._prey == null)):
			rv = f
	if rv != null and is_instance_valid(rv):
		var rp: Vector3 = rv.global_position
		player.melee.hp = 100.0
		await _raid_goto(Vector2(rp.x, rp.z + 11.0), 0.0)
		await _wait(0.8)
		await _shot(RAID + "30_rival")
		print("[raid] 修士 %s：%s 状态 %s 主角气血 %d" % [rv.display_name if is_instance_valid(rv) else "?", "打怪中" if is_instance_valid(rv) and rv._prey != null else "游荡",
				rv.state_name() if is_instance_valid(rv) else "", int(player.melee.hp)])
		if is_instance_valid(rv):
			var cp: Vector3 = rv.global_position
			rv.air_hit(player, {"dmg": 9999999.0, "dir": Vector3.FORWARD, "contact": rv.center()})
			await _wait(0.6)
			player.force_ground()
			player.global_position = Vector3(cp.x + 1.5, level.ground(cp.x, cp.z) + 0.1, cp.z)
			await _wait(0.6)
			await _shot(RAID + "31_rival_chest")
			for _k in 6:
				rd.pick_nearest()      # 一件一张卡片：按 T 一件件拿
			await _wait(0.4)
	print("[raid] 开箱后：背包 %d 件 价值 %d" % [rd.bag.size(), rd.bag_value()])

	# 7. 背包：打开看一眼（2026-12-04 起没有修为丹了，不再服丹）
	rd.hud.toggle_bag()
	await _wait(0.4)
	await _shot(RAID + "40_bag")
	print("[raid] 背包：Lv.%d %d%%（%s期）背包 %d 件" % [rd.lv, int(rd.exp_ratio() * 100.0), player.realm["name"], rd.bag.size()])
	rd.hud.toggle_bag()

	# 8. 撤离：先看一座废阵，再去亮着的那座读条
	player.melee.hp = 100.0
	var dead_e: Dictionary = {}
	var live_e: Dictionary = {}
	for e: Dictionary in rd._extracts:
		if bool(e["active"]) and str(e.get("kind", "gate")) == "gate" and live_e.is_empty():     # 灵石阵要灵石，自检只走古传送阵
			live_e = e
		elif not bool(e["active"]) and dead_e.is_empty():
			dead_e = e
	var dp: Vector3 = dead_e["pos"]
	await _raid_goto(Vector2(dp.x, dp.z + 22.0), 0.0)
	await _wait(1.0)
	await _shot(RAID + "50_extract_dead")
	var lp: Vector3 = live_e["pos"]
	await _raid_goto(Vector2(lp.x, lp.z + 22.0), 0.0)
	await _wait(1.0)
	await _shot(RAID + "51_extract_live")
	rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position = Vector3(lp.x, level.ground(lp.x, lp.z) + 0.6, lp.z)
	await _wait(3.0)
	await _shot(RAID + "52_extracting")
	print("[raid] 撤离读条 %.0f%%" % (float(rd.extract_k) * 100.0))
	await _wait_until(func() -> bool: return not rd.running, 6.0)
	await _wait(0.8)
	await _shot(RAID + "53_result")
	await _wait_until(func() -> bool: return level == null, 10.0)
	await _wait(1.0)
	print("[raid] 回到大厅=%s" % (level == null))
	get_tree().quit()
