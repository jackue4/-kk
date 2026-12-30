extends RefCounted
## 局外存档（2026-11-20 搜打撤三档改造）：境界、灵石、仓库、随身法宝 / 丹符、储物戒，存在 user://xiuxian_profile.json。
## 一局的流程：
##   进图 begin_raid()：随身法宝跟着进去（死了就没了），随身丹符直接放进背包，储物戒原样带着
##   结算 end_raid()：撤出来 → 背包进仓库（仓库满了多出来的按价折成灵石）、法宝回到身上；陨落 → 背包和法宝都丢，储物戒里的保住
##   境界在结算时记下（陨落也不掉境界）；下次开游戏从存下的境界开始（main.gd 开机时读 boot_realm）
## 进图后中途关了游戏（没走到结算）：下次读档时把带进去的法宝、丹符还回来（不算陨落）。
## 自检 / 演示（命令行带 --raid-shot 之类的参数）用另一个存档文件、每次开机清空，不碰玩家的档；加 --keep-profile 保留。
## 2026-11-20 数值框架：存档多记最后在线时间 seen（当年还记丹毒 tox / tox_t，2026-12-04 删了）（每次 save 都记，开机算离线闭关用）；
##   VER 2：曲线变了 10 倍，老存档读进来修为 xp 清零、lv 夹回当前境界；大乘的等级上限跟着 Prog.top_lv（99）。
## 2026-11-23 数值重构（对标 Hammer）VER 3：修为单位按境界放大（Prog.XP_SCALE），xp 按「这一级的进度比例」折算；
##   （当年还把没有境界的老修为丹改成「旧·」丹；2026-12-04 丹都折成灵石了，那一半删了）
## 2026-12-04 VER 4（用户：「我不要做吃丹这种玩法了……唯一可以保留的丹药，就是突破用的」）：修为丹 / 霸主精魄 / 回春丹全删、丹毒删了。
##   存档里（仓库 / 随身 / 储物戒 / 上局没结算的随身）剩下的丹一律按价值折成灵石，见 _purge_pills——每次读档都扫一遍
##   （老包 / 局域网别人的老版本掉出来的丹进了仓库，下次开机也折掉）；结算入库时也直接折（end_raid）
## 2026-12-10 渡劫 / 破境丹删了（修为满了自动升境界）：破境丹 key、残片 frag 也归 _purge_pills 折灵石；
##   读档时 _settle_cult 把卡在老瓶颈、攒着结转修为的存档按新规则一路升上去（境界跟着等级走）
## 2026-12-10 装备系统（参考原神圣遗物，scripts/gear/）VER 5：身上 5 个部位各一件（gear 列表按部位排）；老「法宝」读档时由 Gear.fix 换成同品质的新装备。
##   丢失规则（用户定）：鉴定过的装备永远不丢——穿着进图死了也不丢，背包里的已鉴定装备陨落时退回仓库；只有局内捡到、没带出来的未鉴定装备会丢。
##   撤离入库时普通 / 精良自动鉴定，稀有起在仓库里花钱鉴定（identify）；强化 enhance 吃仓库里的装备当材料；上锁 set_lock 的不会被吃、不能卖。
## 故意不写 class_name：用 preload 引用。

# 只有新入口显式绑定远端，其他开发和自检流程仍走原路径。
const RemoteActions := preload("res://scripts/net_v2/account_actions.gd")
const REMOTE_LOCK := "联机账号暂未开放此操作"
const Gear := preload("res://scripts/gear/gear.gd")      # gear.gd 不 preload 本文件，不成环
const Items := preload("res://scripts/raid_items.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")   # ECON-V4 价格和上限
const Prog := preload("res://scripts/progression.gd")   # Prog 只 preload raid_data，这里在运行时被它 load，不成环
## 2026-11-25 主干解耦：英雄选择存在这里（全部免费）。hero_defs 只 preload heroes/def_*，def_* 不 preload 别的，不成环
const HeroDefs := preload("res://scripts/hero_defs.gd")

const PATH := "user://xiuxian_profile.json"
const TEST_PATH := "user://xiuxian_profile_selftest.json"
const OLD_STASH := "user://xiuxian_stash.json"     # 改造前的仓库（只记了带出来的东西和总价）
const VER := 6      # 2026-12-10 LV-90：6 = 9 段位 × 10 级（老档按 Prog.from_old 换算，见 _migrate_v6）
## 仓库格数是 stash_cap()，从 60 扩到 120。算的是格子不是件数：
## 异植（kind = herb）同名同品阶的叠成一格，一格最多 STACK_MAX 件；别的东西照旧一件一格。
## 存档里还是一件一条（炼丹按名字数件数、出售、搬进储物戒都一件一件，不用改），只是「占几格」按叠算；界面上怎么叠见 stacks_of
const STACK_MAX := 99
const GEAR_SLOTS := 5            # 2026-12-10：徽章 / 手套 / 腕表 / 核心 / 护目镜各一件（原来 3 件法宝）
const CARRY_SLOTS := 4
const RING_START := 1
const RING_MAX := 4
const KIT_LINE := 200            # 信用点低于这个、身上和仓库里都没有装备时，可以领一份新手补给
const RAID_LOCK := "人在外面呢，回学院再收拾"   # 2026-11-21 QA BUG-01，见 in_raid()
## 正常游玩时允许出现的命令行参数（其余的都算自检 / 演示）
const PLAY_ARGS := ["--touch", "--warm", "--sliced", "--keep-profile"]

static var _d: Dictionary = {}
static var _remote_mode := false
static var _actions: RemoteActions
# 只在法诀确认结果变化时重载当前施法器，查看仓库或心跳基线不会反复重编诀链。
static var _confirmed_fajue_loadout: Array = []
static var notice := ""          # 读档时要告诉玩家的话（洞府界面顶上显示一次）
static var _boot_seen := -1.0    # 2026-11-20 数值框架：读档那一刻文件里记的「最后在线」时间（hub_hall.gd 开机结算离线闭关时取走一次）
## 2026-11-26 上古传承：无界面自检脚本（-s 跑的 SceneTree 脚本没有用户参数，test_mode() 是 false）把存读档改到这个文件，免得碰玩家的档
static var path_override := ""


## field = 怪和招式在本机算、收益由服务端核对的房间。只有它才收发随账号走的进度、才在存档抖动时自动核对账号
static func bind_remote(transport: RefCounted, field := false) -> void:
	# 绑定前不读用户文件，重新绑定也不能把旧会话、旧账号或旧的离线时间带进来。
	unbind_remote()
	_remote_mode = true
	# 同进程由自检切到真实房间时也要丢弃本地缓存引用，旧界面持有的字典不能变成本人档案。
	_d = {}
	notice = ""
	_boot_seen = -1.0
	_actions = RemoteActions.new(transport)
	_actions.field_mode = field
	_actions.refreshed.connect(_refresh_remote_fajue)


static func unbind_remote() -> void:
	# 最终退出时只清理网络回调。即便失败或重试也不能偷偷切回本地档。
	if _actions != null:
		_actions.close()
		_actions = null
	_confirmed_fajue_loadout.clear()


static func is_remote() -> bool:
	return _remote_mode


static func remote_ready() -> bool:
	return _actions != null and _actions.is_ready()


## 能不能动、能不能出招。买卖、换装、升级仍看 remote_ready()
static func remote_playable() -> bool:
	return _actions != null and _actions.can_play()


static func remote_actions() -> RemoteActions:
	return _actions


## 新手任务、座驾、已读标记的账号副本。没开这项或还没收到时为空
static func remote_notes() -> Dictionary:
	return _actions.notes() if _actions != null else {}


static func remote_note(what: String, state: Dictionary) -> void:
	if _actions != null:
		_actions.put_note(what, state)


# 传承页必须等本人视图就绪，缺片不触发本地旧档初始化或发礼。
static func remote_inherit() -> Dictionary:
	return _actions.field("inherit", {}) if _actions != null else {}


static func has_remote_inherit() -> bool:
	return _actions != null and _actions.has_inherit()


# 教学和提示读取各自的已确认来源，不从本机档补权限或试用次数。
static func remote_tutorial() -> Dictionary:
	return _actions.field("tutorial", {}) if _actions != null and _actions.is_ready() else {}


static func remote_tutorial_settings() -> Dictionary:
	return _actions.tutorial_settings() if _actions != null and _actions.is_ready() else {}


## 服务端时间（毫秒），没收到时为 0。任务倒计时和换周提示用它，不用本机时间
static func remote_now_ms() -> int:
	return _actions.now_ms() if _actions != null else 0


## 任务进度的确认副本，形状由任务模块（scripts/dailyquest/）定
static func remote_quest() -> Dictionary:
	return _actions.field("quest", {}) if _actions != null else {}


## 都市计划的确认副本，形状由 scripts/season/sp_data.gd 核对
static func remote_season() -> Dictionary:
	return _actions.field("season", {}) if _actions != null else {}


# PF-138 武器经验：服务端确认档的副本（{fist, sword, fajue} 各 [等级, 本级已攒]），没收到时为空。
static func remote_wxp() -> Dictionary:
	return _actions.field("wxp", {}) if _actions != null else {}


static func remote_fajue() -> Dictionary:
	return _actions.field("fajue", {}) if _actions != null else {}


static func has_remote_fajue() -> bool:
	return _actions != null and _actions.has_fajue()


static func remote_fajue_mark(field_name: String, id: String) -> int:
	return _actions.fajue_mark(field_name, id) if _actions != null else 0


static func _refresh_remote_fajue() -> void:
	# 页面可能在回执到来前关闭，施法器仍要从本人确认档更新，不能读取页面的预览选择。
	var fajue := remote_fajue()
	if fajue.is_empty():
		return
	var loadout := [realm(), fajue.get("chain", []), fajue.get("xinfa", [])]
	if loadout == _confirmed_fajue_loadout:
		return
	var tree := Engine.get_main_loop() as SceneTree
	var actor := tree.get_first_node_in_group("player") if tree != null else null
	if actor != null:
		var caster: Variant = actor.get("fajue")
		if is_instance_valid(caster) and caster.has_method("reload"):
			_confirmed_fajue_loadout = loadout
			caster.call("reload")


static func test_mode() -> bool:
	if _remote_mode:
		return false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and not PLAY_ARGS.has(a) and not a.begins_with("--scale3d"):
			return true
	return false


static func _path() -> String:
	if path_override != "":
		return path_override
	# 2026-12-10：几个会话同时跑自检时各用各的测试存档（`-- --profile-tag=gear` → xiuxian_profile_selftest_gear.json），开机清空时别把别人的清了
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--profile-tag="):
			return TEST_PATH.replace(".json", "_%s.json" % a.trim_prefix("--profile-tag=").validate_filename())
	return TEST_PATH if test_mode() else PATH


static func _fresh() -> Dictionary:
	return {"ver": VER, "lingshi": int(Econ.ECON.START_CREDITS), "diamonds": int(Econ.ECON.START_DIAMONDS), "shards": 0, "realm": 0, "lv": 1, "xp": 0.0, "stash": [], "gear": [], "carry": [], "ring": [],
			"ring_cap": RING_START, "stash_cap": int(Econ.ECON.STASH_START), "live": null, "stats": _fresh_stats(),
			"seen": 0.0,      # 2026-11-20 数值框架：最后在线（unix 秒；2026-12-04 丹毒删了）
			# 2026-11-26 上古传承（scripts/inherit/inherit_store.gd 读写、就地核对类型）。空的 = 还没发见面礼：
			#   store.data() 第一次读到时发一次（化龙 Lv1 已装配，记 granted）；老存档没有这个键 → 这里的 {} 留着 → 同样补发一次
			"inherit": {},
			"hero": HeroDefs.DEFAULT,      # 2026-11-25 主干解耦：选的英雄（hero_defs.gd 的 id）；2026-12-03 起只跟着 weapon 走（weapon 的底层招式表）
			"weapon": HeroDefs.WEAPON_DEFAULT}      # 2026-12-03 一个主角 + 三把武器：上次手里拿的武器（fist / sword / fajue）


## 战绩：raids 入境 / out 撤离 / dead 陨落 / best 单局带出最高价值；2026-11-25 加 kills 杀怪 / pk_kills 击杀真人 / arena_wins 擂台胜
const STAT_KEYS := ["raids", "out", "dead", "best", "kills", "pk_kills", "arena_wins"]
static func _fresh_stats() -> Dictionary:
	var st := {}
	for k: String in STAT_KEYS:
		st[k] = 0
	return st


static func data() -> Dictionary:
	if _remote_mode:
		# 只提供临时显示副本，未加载时余额和等级均为空值标记 0，不创建本地新号。
		# 传承和法诀的初始化只由服务端执行，空视图也要阻止旧入口重复授予见面礼。
		var view: Dictionary = _actions.snapshot() if _actions != null else {}  # 整档读取也不能泄漏嵌套物品引用。
		view.merge({"lv": 0, "xp": 0.0, "realm": 0, "lingshi": 0, "diamonds": 0, "shards": 0, "ring_cap": 0, "stash_cap": 0, "garage": [], "blade": ["aurora"], "weekly": [0, 0, 0, 0, 0],
				"stash": [], "gear": [], "carry": [], "ring": [], "stats": _fresh_stats(),
				"inherit": {"granted": true}, "fajue": {"own": {}}})
		return view
	if _d.is_empty():
		_load()
	return _d


## 2026-11-25 主干解耦：11-24 ~ 11-25 搜打撤版本把选的英雄存在 user://xiuxian_ex_profile.json 的 "hero"。
## 老存档里还没有 hero 键时读它一次（只读，不改那个文件）；读不到 / 不认识就用默认英雄。
static func _ex_hero() -> String:
	var p := "user://xiuxian_ex_profile.json"
	if not FileAccess.file_exists(p):
		return HeroDefs.DEFAULT
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return HeroDefs.DEFAULT
	var v: Variant = JSON.parse_string(f.get_as_text())
	if v is Dictionary and (v as Dictionary).get("hero") is String and HeroDefs.has(str(v["hero"])):
		return str(v["hero"])
	return HeroDefs.DEFAULT


static func _load() -> void:
	# 避免旧调用绕过 data() 触发本地迁移、修正装备或补结算。
	if _remote_mode:
		return
	_d = _fresh()
	var path := _path()
	var keep := OS.get_cmdline_user_args().has("--keep-profile")
	if test_mode() and not keep:
		_gm_max()
		save()
		return
	var saved := _read_file(path)
	if not saved.is_empty() or FileAccess.file_exists(path):
		var old_ver := VER
		if not saved.is_empty():
			var src: Dictionary = saved
			for k: String in _d.keys():
				if src.has(k):
					_d[k] = src[k]
			# 2026-11-26：这一版不认识的顶层键原样留着、下次存盘照写回去（别的版本 / 分支加的字段，例如老包读新档时的
			# inherit）——不然老包存一次就把它们丢了，回到新版本时上古传承收藏清空、见面礼重发
			for k: Variant in src.keys():
				if k is String and not _d.has(k):
					_d[k] = src[k]
			if not src.has("hero"):
				_d["hero"] = _ex_hero()      # 2026-11-25 主干解耦：搜打撤那几天英雄存在另一个存档里，读一次带过来
			# 2026-11-20 数值框架：文件里的「最后在线」先记下（下面任何一次 save 都会把它改成现在）
			_boot_seen = _num(src.get("seen", 0.0))
			old_ver = int(_num(src.get("ver", 1.0)))
		_fix_types()
		if old_ver < 2:
			_migrate_v2()
		if old_ver < 3:
			_migrate_v3()
		if old_ver < 6:
			_migrate_v6()
		_purge_pills()      # 2026-12-04：在 _recover_live 之前，上局没结算的随身丹也一起折（2026-12-10 起破境丹 / 残片也折）
		_settle_cult()      # 2026-12-10：老瓶颈上攒着的修为按新规则升上去
		_rename_old_items()      # 2026-12-10 超能学院换皮：灵草 / 灵材改成异植 / 能晶的新名字
		_recover_live()
		return
	if not test_mode() and FileAccess.file_exists(OLD_STASH):
		_migrate_old()
	save()


## 2026-12-08 用户：「将玩家等级调到最高，方便我测试」—— 启动参数 `--max-lv`：自检 / 试玩用的那份存档（每次开机清空）直接是大乘 99 级。
## 带 `--` 参数就走测试存档，所以不碰玩家的正式档
static func _gm_max() -> void:
	if OS.get_cmdline_user_args().has("--max-lv"):
		_d["realm"] = Prog.REALMS - 1
		_d["lv"] = Prog.MAX_LV
		_d["xp"] = 0.0


## JSON 读回来的数字都是 float：几个要当整数用的字段转回来
static func _fix_types() -> void:
	_d["lingshi"] = int(_d.get("lingshi", 0))
	_d["realm"] = clampi(int(_d.get("realm", 0)), 0, Prog.REALMS - 1)
	_d["lv"] = int(_d.get("lv", 1))
	_d["xp"] = float(_d.get("xp", 0.0))
	_d["diamonds"] = maxi(int(_num(_d.get("diamonds", 0))), 0)
	_d["shards"] = maxi(int(_num(_d.get("shards", 0))), 0)
	_d["ring_cap"] = clampi(int(_d.get("ring_cap", RING_START)), RING_START, RING_MAX)
	_d["stash_cap"] = clampi(int(_num(_d.get("stash_cap", Econ.ECON.STASH_START))) / 10 * 10, int(Econ.ECON.STASH_START), Econ.STASH_MAX)
	var mig := 0
	for k: String in ["stash", "gear", "carry", "ring"]:
		if not (_d.get(k) is Array):
			_d[k] = []
		var list: Array = _d[k]
		for it: Variant in list:
			if it is Dictionary:
				if str((it as Dictionary).get("kind", "")) == "gear" and int(_num((it as Dictionary).get("gv", 0))) < Gear.GV:
					mig += 1
				_fix_item(it)
		# 灵果随灵田取消，读到就丢
		_d[k] = list.filter(func(x: Variant) -> bool: return x is Dictionary and not bool((x as Dictionary).get("fruit", false)))
	_tidy_worn()
	if mig > 0:
		var msg := "原来的 %d 件法宝已换成同品质的新装备" % mig
		notice = msg if notice == "" else notice + "；" + msg
	if not (_d.get("stats") is Dictionary):
		_d["stats"] = _fresh_stats()
	var st: Dictionary = _d["stats"]
	for k: String in STAT_KEYS:      # 2026-11-25：老存档缺的战绩键补 0，JSON 读回来的 float 转回整数
		st[k] = int(_num(st.get(k, 0)))
	# 2026-11-25 主干解耦：英雄 id 不认识（改名 / 坏数据 / 老存档没有）就回落到默认
	if not (_d.get("hero") is String) or not HeroDefs.has(str(_d["hero"])):
		_d["hero"] = HeroDefs.DEFAULT
	# 2026-12-03 武器：老存档没有 weapon 键 → 按原来选的英雄换（苍鸿 = 剑，镇岳 / 霜华 = 拳）
	if not (_d.get("weapon") is String) or not HeroDefs.weapon_ids().has(str(_d["weapon"])):
		_d["weapon"] = HeroDefs.weapon_of_hero(str(_d.get("hero", "")))
		_d["hero"] = HeroDefs.weapon_hero(str(_d["weapon"]))
	# 2026-11-20 数值框架：最后在线是 float（坏数据当 0）。2026-12-04 丹毒删了，老存档里的键一并去掉
	_d.erase("tox")
	_d.erase("tox_t")
	_d["seen"] = _num(_d.get("seen", 0.0))
	_d.erase("farm")
	if not (_d.get("inherit") is Dictionary):   # 2026-11-26 上古传承（inherit_store.gd 的 data() 再逐项核对、转 int、补发见面礼）
		_d["inherit"] = {}


## 数字字段的兜底读法：不是数（null、字符串）就当 0
static func _num(v: Variant) -> float:
	return float(v) if (v is float or v is int) else 0.0


## 2026-11-20 数值框架：VER 1 → 2。修为曲线放大了约 10 倍，旧的 xp 没法折算，清零；lv 保留、夹进当前境界的几级里
static func _migrate_v2() -> void:
	var r := int(_d["realm"])
	_d["lv"] = clampi(int(_d["lv"]), r * Prog.OLD_LV_PER_REALM + 1, Prog.old_top_lv(r))      # 老曲线（3 级一境），之后 _migrate_v6 再换成 10 级
	_d["xp"] = 0.0


## 2026-11-23 数值重构（对标 Hammer）：VER 2 → 3。
##   修为：每级需求按境界放大了（Prog.XP_SCALE），按「这一级的进度比例」折算（frac = xp / 旧需求）；卡在瓶颈的（frac ≈ 1）直接记成新需求，
##     免得乘出来的小数差一点点、读档后不再算瓶颈。lv / 境界不动。
##   （老修为丹改「旧·」丹那一半 2026-12-04 删了：丹一律由 _purge_pills 折成灵石）
static func _migrate_v3() -> void:
	var lv := int(_d.get("lv", 1))
	var old_need := Prog.xp_need_v2(lv)
	if old_need > 0.0:
		var frac := maxf(float(_d.get("xp", 0.0)), 0.0) / old_need
		_d["xp"] = Prog.old_xp_need(lv) if frac >= 1.0 - 1.0e-9 else frac * Prog.old_xp_need(lv)      # 老曲线，之后 _migrate_v6 再换


## 2026-12-10 LV-90：VER 5 → 6。等级从「8 境 × 3 级、最高 99」换成「9 段位 × 10 级、最高 90」：
##   · 修为：这一境攒下的修为原样带进新段位，一路升上去（Prog.from_old；前 7 境落在同一段位里，老大乘 25 级以后的升进神格者）；段位跟着等级走（只升不降）
##   · 装备等级（ilv，局内掉的 = 当地怪的等级）：按 Prog.lv_from_old 换（第 1 / 2 / 3 层 → 第 1 / 5 / 10 级）
static func _migrate_v6() -> void:
	var r0 := int(_d.get("realm", 0))
	var lv0 := int(_d.get("lv", 1))
	var nx: Array = Prog.from_old(lv0, float(_d.get("xp", 0.0)))
	_d["lv"] = int(nx[0])
	_d["xp"] = float(nx[1])
	_d["realm"] = clampi(maxi(r0, Prog.realm_of(int(nx[0]))), 0, Prog.REALMS - 1)
	var lists: Array = []
	for k: String in ["stash", "gear", "carry", "ring"]:
		if _d.get(k) is Array:
			lists.append(_d[k])
	var live: Variant = _d.get("live")
	if live is Dictionary:
		for k2: String in ["gear", "carry"]:
			if (live as Dictionary).get(k2) is Array:
				lists.append((live as Dictionary)[k2])
	var n := 0
	for list: Array in lists:
		for it: Variant in list:
			if it is Dictionary and str((it as Dictionary).get("kind", "")) == "gear" and (it as Dictionary).has("ilv"):
				(it as Dictionary)["ilv"] = Prog.lv_from_old(int((it as Dictionary)["ilv"]))
				n += 1
	print("[profile] LV-90 迁移：老 Lv.%d → Lv.%d（%s），装备等级换算 %d 件" % [lv0, int(_d["lv"]), Realm.LIST[int(_d["realm"])]["name"], n])
	_d["ver"] = VER
	save()


## 不再有的丹药类（2026-12-04 修为丹 / 霸主精魄 / 回春丹 pill；2026-12-10 破境丹 key、破境丹残片 frag）
const GONE_KINDS := ["pill", "key", "frag"]


## 仓库 / 随身 / 储物戒 / 上局没结算的随身里的 GONE_KINDS 一律拿掉，按每颗的价值（value）折成灵石记进存档；有折的就在洞府提示一句（notice）
static func _purge_pills() -> void:
	var n := 0
	var v := 0
	var lists: Array = []
	for k: String in ["stash", "carry", "ring"]:
		if _d.get(k) is Array:
			lists.append(_d[k])
	var live: Variant = _d.get("live")
	if live is Dictionary and (live as Dictionary).get("carry") is Array:
		lists.append((live as Dictionary)["carry"])
	for list: Array in lists:
		for i in range(list.size() - 1, -1, -1):
			var it: Variant = list[i]
			if it is Dictionary and str((it as Dictionary).get("kind", "")) in GONE_KINDS:
				v += maxi(int(_num((it as Dictionary).get("value", 0))), 0)
				n += 1
				list.remove_at(i)
	if n == 0:
		return
	_d["lingshi"] = int(_d.get("lingshi", 0)) + v
	var msg := "丹药取消了（杀怪直接涨修为、修为满了自动突破），身上和背包里的 %d 颗丹 / 残片折成 %d 信用点" % [n, v]
	notice = msg if notice == "" else notice + "；" + msg
	save()


## 2026-12-10 不再渡劫：境界 = 等级所在的境界（只升不降）；老存档卡在瓶颈、xp 攒过了这一级需求的（Hammer 结转），
## 按 Prog.add_xp 一路升上去（跨境换算单位）。没有要升的就什么都不做
static func _settle_cult() -> void:
	var r := int(_d["realm"])
	var cu := cult(r)
	var lv := int(cu[0])
	var xp := float(cu[1])
	var over := xp - Prog.xp_need(lv) if lv < Prog.MAX_LV else -1.0
	if over < 0.0 and Prog.realm_of(lv) <= r:
		return
	if over >= 0.0:
		var res := Prog.add_xp(lv, 0.0, Prog.xp_need(lv) + over)
		lv = int(res[0])
		xp = float(res[1])
	_d["lv"] = lv
	_d["xp"] = xp
	_d["realm"] = maxi(r, Prog.realm_of(lv))
	print("[profile] 老瓶颈上的修为升上去：境界 %d → %d，Lv.%d" % [r, int(_d["realm"]), lv])
	save()


## 2026-12-10 超能学院换皮：仓库 / 随身 / 储物戒 / 上局没结算的随身里的灵草 / 灵材按 Items.RENAMED 改成新名字
##（kind、品阶、价值都不变，只改 name；仓库按名字叠格、坊市按名字数件数，所以必须改）。每次读档都扫一遍，没有老名字就什么都不做
static func _rename_old_items() -> void:
	var lists: Array = []
	for k: String in ["stash", "carry", "ring"]:
		if _d.get(k) is Array:
			lists.append(_d[k])
	var live: Variant = _d.get("live")
	if live is Dictionary and (live as Dictionary).get("carry") is Array:
		lists.append((live as Dictionary)["carry"])
	var n := 0
	for list: Array in lists:
		for it: Variant in list:
			if it is Dictionary and Items.rename_old(it as Dictionary):
				n += 1
	if n > 0:
		print("[profile] 老存档的灵草 / 灵材改名 %d 件" % n)
		save()


## 2026-12-04：别人（老版本）掉出来的丹捡进来了——不入库，按价值算灵石。返回折了多少灵石（不是丹返回 -1）。2026-12-10 起破境丹 / 残片同样
static func pill_value(it: Dictionary) -> int:
	if not (str(it.get("kind", "")) in GONE_KINDS):
		return -1
	return maxi(int(it.get("value", 0)), 0)


static func _fix_item(it: Dictionary) -> void:
	if str(it.get("kind", "")) == "gear":
		Gear.fix(it, int(_num(_d.get("lv", 1))))      # 2026-12-10 装备：老法宝换新装备、数字转 int、补字段
		return
	# grade：2026-11-20 修为丹的品质；realm / min_realm：2026-11-23 修为丹的境界锁（JSON 读回来是 float，== 比较会出错）
	for k: String in ["tier", "value", "amt", "to", "region", "heal", "grade", "realm", "min_realm"]:
		if it.has(k):
			it[k] = int(it[k])


## 上次进图没走到结算（关了游戏 / 崩了）：带进去的东西还回来
static func _recover_live() -> void:
	var live: Variant = _d.get("live")
	if not (live is Dictionary):
		_d["live"] = null
		return
	var l: Dictionary = live
	var back := 0
	if l.get("gear") is Array:
		_d["gear"] = l["gear"]
		back += (l["gear"] as Array).size()
		for it: Variant in _d["gear"]:
			if it is Dictionary:
				_fix_item(it)
		_tidy_worn()
	if l.get("carry") is Array:
		for it: Variant in l["carry"]:
			if it is Dictionary:
				_fix_item(it)
				(_d["stash"] as Array).append(it)
				back += 1
	_d["live"] = null
	if back > 0:
		var msg := "上次入境没有正常结束，随身的 %d 件已归还" % back
		notice = msg if notice == "" else notice + "；" + msg      # 2026-11-23：别冲掉 VER 3 迁移的提示
	save()


## 改造前的仓库：东西按品阶换成新物品，累计价值折一成灵石
static func _migrate_old() -> void:
	var f := FileAccess.open(OLD_STASH, FileAccess.READ)
	if f == null:
		return
	var v: Variant = JSON.parse_string(f.get_as_text())
	if not (v is Dictionary):
		return
	var od: Dictionary = v
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261120
	var n := 0
	for it: Variant in od.get("items", []):
		if not (it is Dictionary) or stash_slots(_d["stash"]) >= stash_cap():
			continue
		var t := int((it as Dictionary).get("tier", 0))
		var k := str((it as Dictionary).get("kind", ""))
		# 2026-11-23：丹按境界了，改造前的丹一律给炼气的本境丹（新档就是炼气；按品阶对境界会塞一堆吃不了的高境界丹）
		if k == "pill":
			continue      # 2026-12-04 没有修为丹了：改造前的丹不再换（总价那一成灵石照给）
		var ni := Items.mat(t) if k == "mat" else Items.rand_gear(t, rng)
		ni["value"] = int((it as Dictionary).get("value", ni["value"]))
		(_d["stash"] as Array).append(ni)
		n += 1
	_d["lingshi"] = int(Econ.ECON.START_CREDITS) + int(int(od.get("total", 0)) * 0.1)
	if n > 0:
		notice = "旧存档里的 %d 件搬进背包了" % n


static func save() -> void:
	# 旧玩法的保存请求不能写本地文件，也不能把整档回传给服务端。
	if _remote_mode:
		return
	if _d.is_empty():
		return      # 还没读过档：没有可存的（以前会把空字典写进去，冲掉整份存档）
	_d["seen"] = Time.get_unix_time_from_system()     # 2026-11-20 数值框架：最后在线，开机算离线闭关
	_write_file(_path(), JSON.stringify(_d))


# 写到一半断电、关页面都不能毁掉存档：先完整写到旁边，再把旧的那份改名留底，最后换上新的。文件内容和以前一样。
static func _write_file(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("[profile] 存档写不了：%s" % error_string(FileAccess.get_open_error()))
		return false
	var ok := f.store_string(text)
	f.close()
	if not ok:
		# 磁盘满了之类：旧档原样留着，等下次再写
		push_warning("[profile] 存档没写完整，保留上一份")
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	var e := DirAccess.rename_absolute(tmp, path)
	if e != OK:
		push_warning("[profile] 存档换名失败：%s" % error_string(e))
	return e == OK


## 正式的读不出来就依次看刚写好没换上的、上一份留底。坏掉的另存一份 .bad，不直接盖掉。都没有返回空
## 正式的不在、旁边也没有写了一半的 = 玩家自己删了档，从头开始，不能拿留底把它变回来
static func _read_file(path: String) -> Dictionary:
	var bad := false
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"):
		return {}
	for p: String in [path, path + ".tmp", path + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(p)) == OK and parser.data is Dictionary and not (parser.data as Dictionary).is_empty():
			if p != path:
				push_warning("[profile] 存档%s，改用 %s" % ["读不懂" if bad else "不在了", p.get_file()])
			return parser.data
		if p == path:
			bad = true
			DirAccess.copy_absolute(p, p + ".bad")
	return {}


## 2026-11-20 数值框架：开机读档时文件里记的「最后在线」（unix 秒）。只给一次（hub_hall.gd 开机结算离线闭关），之后返回 -1；
## 第一次开游戏 / 自检存档返回 <= 0（Prog.settle_offline 据此不结算）
static func take_boot_seen() -> float:
	# 离线修为由服务端按已释放租约的时间结算，客户端不再推算。
	if _remote_mode:
		return -1.0
	data()
	var s := _boot_seen
	_boot_seen = -1.0
	return s


# ---------- 读 ----------

# 远端满仓有 5940 件。只读取需要的字段，容器副本由代理隔离，不让旧界面改动缓存。
static func _field(key: String, fallback: Variant) -> Variant:
	if _remote_mode:
		return _actions.field(key, fallback) if _actions != null else fallback
	return data().get(key, fallback)


static func lingshi() -> int:
	return int(_field("lingshi", 0))


static func diamonds() -> int:
	return int(_field("diamonds", 0))


## 觉醒碎片
static func shards() -> int:
	return int(_field("shards", 0))


## 仓库现在有几格
static func stash_cap() -> int:
	return int(_field("stash_cap", 0 if _remote_mode else Econ.ECON.STASH_START))


## 本周 [周序号, 已撤出的搜点份数, 已撤出的首领份数, 已用定制次数, 局内入账的觉醒碎片]。
## 页面一直开着跨过周一 04:00（北京时间）时，账号数据还停在上一周，按服务端时间认出来就算从零开始
static func weekly() -> Array:
	var row: Array = _field("weekly", [0, 0, 0, 0, 0])
	var now := remote_now_ms()
	var week := floori(float(floori(float(now + 4 * 3600000) / 86400000.0) + 3) / 7.0)
	return [week, 0, 0, 0, 0] if now > 0 and week > int(row[0]) else row


static func realm() -> int:
	return int(_field("realm", 0))


## 修为（2026-11-20 起存档，大厅里一键服丹要有地方记）：境界内的小等级 lv 和这一级攒了多少经验 xp。
## 每个段位 10 级（2026-12-10 LV-90 前是每境 3 级；Prog.LV_PER_REALM）；lv 夹在当前段位那十级之内（大厅里按数字键换境界时自动对齐）。
## 2026-11-20 数值框架：上限改用 Prog.top_lv（大乘没有瓶颈，一路到 99 级；以前越过 24 级会被当成越界清零）。
## 返回 [lv, xp]
static func cult(realm_idx: int) -> Array:
	# 远端只展示实际收到的修为，不能按界面传进来的境界推高等级。
	if _remote_mode:
		return [lv(), float(_field("xp", 0.0))]
	var lo := realm_idx * Prog.LV_PER_REALM + 1
	var lv := int(data().get("lv", 1))
	if lv < lo or lv > Prog.top_lv(realm_idx):
		return [lo, 0.0]
	return [lv, float(data().get("xp", 0.0))]


static func set_cult(lv: int, xp: float) -> void:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return
	data()["lv"] = lv
	data()["xp"] = xp
	save()


## 战绩字典（键见 STAT_KEYS）
static func stats() -> Dictionary:
	# 战绩同样只给副本，保护内部计数。
	return _field("stats", _fresh_stats())


## 战绩加 n（key 不在 STAT_KEYS 里也照记，读的时候按 0 补）；存盘
static func add_stat(key: String, n: int = 1) -> void:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return
	var st := stats()
	st[key] = int(_num(st.get(key, 0))) + n
	save()


## 灵石加 n（n 可以是负数，结果不低于 0）；存盘。局内局外都能调（擂台奖励、局内拾取折算之类）
static func add_lingshi(n: int) -> void:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return
	data()["lingshi"] = maxi(lingshi() + n, 0)
	save()


# ---------- 武器（2026-12-03：一个主角 + 拳 / 剑 / 法诀，按等级开放，局内一颗「换」切）----------

## 上次手里拿的武器（一定是 HeroDefs.WEAPONS 里的；开放没开放由 player / unlocks 判断）
static func weapon() -> String:
	# 切换待确认期间继续显示旧的已确认值。
	var w := str(_field("weapon", HeroDefs.WEAPON_DEFAULT))
	return w if HeroDefs.weapon_ids().has(w) else HeroDefs.WEAPON_DEFAULT


## 记下手里换成了哪把（局内也能换：只是记一下下次拿哪把，不算改装备）
static func set_weapon(id: String) -> void:
	# 沿用现有切换入口，只有带请求号的服务端确认才能改变档案中的选择。
	if _remote_mode:
		if _actions != null:
			_actions.select_weapon(id)
		return
	if not HeroDefs.weapon_ids().has(id):
		return
	var d := data()
	if str(d.get("weapon", "")) == id:
		return
	d["weapon"] = id
	d["hero"] = HeroDefs.weapon_hero(id)
	save()


## 主角底下用的招式表 id（= 手里那把武器的；老接口，展台 / 说明还在用）
static func hero() -> String:
	return HeroDefs.weapon_hero(weapon())


## 2026-12-03 起不再选英雄：入境页那一排英雄按钮不出了
static func hero_ids() -> Array:
	return []


## 老接口：按招式表 id 换武器（苍鸿 = 剑，其余 = 拳）。局内返回 RAID_LOCK
static func set_hero(id: String) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	if not HeroDefs.has(id):
		return "未知英雄"
	set_weapon(HeroDefs.weapon_of_hero(id))
	return ""


## 开机时主角的境界：自检 / 演示一律从炼气开始（它们自己会设）
static func boot_realm() -> int:
	if test_mode() and not OS.get_cmdline_user_args().has("--max-lv"):   # --max-lv 见 _gm_max
		return 0
	return realm()


static func stash() -> Array:
	# 整仓按需复制，其他界面读取等级或饰品时不必触碰仓库。
	return _field("stash", [])


## 这件东西在仓库里能不能和同样的叠成一格（异植；2026-12-04 丹药删了）
static func stacks(it: Dictionary) -> bool:
	return str(it.get("kind", "")) == "herb"


## 哪些算「同样的」：种类、名字、品阶、被动都一样；价值差几点不管
static func stack_key(it: Dictionary) -> String:
	if str(it.get("kind", "")) == "gear":
		return "gear|" + str(it.get("uid", ""))      # 2026-12-10：每件装备独一份（词条各不相同）
	return "%s|%s|%d|%s|%d" % [str(it.get("kind", "")), str(it.get("name", "")), int(it.get("tier", 0)), str(it.get("fx", "")), int(it.get("amt", 0))]


## 把一列东西叠起来：[[这一叠第一件的下标, 件数], ...]，按第一次出现的先后排。异植满 STACK_MAX 件另起一叠，和 stash_slots 一致
static func stacks_of(list: Array) -> Array:
	var out: Array = []
	var at := {}
	for i in list.size():
		var key := stack_key(list[i])
		if at.has(key) and not (stacks(list[i]) and int((out[int(at[key])] as Array)[1]) >= STACK_MAX):
			var st: Array = out[int(at[key])]
			st[1] = int(st[1]) + 1
		else:
			at[key] = out.size()
			out.append([i, 1])
	return out


## 仓库（或给定的一列）占了几格：异植同样的每 STACK_MAX 件一格，别的一件一格
static func stash_slots(list: Variant = null) -> int:
	var l: Array = stash() if list == null else list
	var n := 0
	var cnt := {}
	for it: Variant in l:
		if it is Dictionary and stacks(it):
			var k := stack_key(it)
			var c := int(cnt.get(k, 0))
			if c % STACK_MAX == 0:
				n += 1
			cnt[k] = c + 1
		else:
			n += 1
	return n


## 再往仓库（或给定的一列）放 extra 件和 it 一样的东西，格子够不够
static func stash_fits(it: Dictionary, extra := 1, list: Variant = null) -> bool:
	var l: Array = stash() if list == null else list
	var used := stash_slots(l)
	if not stacks(it):
		return used + extra <= stash_cap()
	var k := stack_key(it)
	var c := 0
	for o: Variant in l:
		if o is Dictionary and stacks(o) and stack_key(o) == k:
			c += 1
	var need := ceili(float(c + extra) / float(STACK_MAX)) - ceili(float(c) / float(STACK_MAX))
	return used + need <= stash_cap()


static func gear() -> Array:
	# 旧入口会直接修改容器，远端必须取得独立副本。
	return _field("gear", [])


static func carry() -> Array:
	# 旧入口会直接修改容器，远端必须取得独立副本。
	return _field("carry", [])


static func ring() -> Array:
	# 旧入口会直接修改容器，远端必须取得独立副本。
	return _field("ring", [])


static func ring_cap() -> int:
	return int(_field("ring_cap", 0))


static func wealth() -> int:
	var v := lingshi()
	for k: String in ["stash", "gear", "carry", "ring"]:
		# 分别读取各容器，避免重复复制整档。
		for it: Dictionary in _field(k, []):
			v += int(it.get("value", 0))
	return v


# ---------- 一局 ----------

## 进图：返回 {gear, carry, ring}（都是拷贝）；随身丹符从存档里拿走（进了背包）
static func begin_raid() -> Dictionary:
	# 联机出战与撤离资产仍待后续接管，不能发放本地随身物或增加战绩。
	if _remote_mode:
		return {"gear": [], "carry": [], "ring": []}
	var d := data()
	var out := {"gear": (d["gear"] as Array).duplicate(true), "carry": (d["carry"] as Array).duplicate(true),
			"ring": (d["ring"] as Array).duplicate(true)}
	d["live"] = {"gear": out["gear"], "carry": out["carry"]}
	d["carry"] = []
	(d["stats"] as Dictionary)["raids"] = int((d["stats"] as Dictionary).get("raids", 0)) + 1
	save()
	return out


## 结算。返回 {stashed: 进仓库几件, sold: 仓库满了折成灵石几件, sold_value, lost_gear: 恒 0（2026-12-10 起穿着的不丢）,
##   ident: 撤离时自动鉴定了几件（普通 / 精良）, kept: 陨落时退回仓库的已鉴定装备几件, lost_unid: 陨落丢了几件未鉴定装备}
## 2026-11-20 数值框架：境界只升不降（取 max）；局内不再改修为（心得由 raid_manager 在调这里之前用 Prog 直接写进存档），
##   所以调用方传 lv = -1（<= 0）时不碰 lv / xp；还传正数的老调用照旧写。
static func end_raid(ok: bool, bag: Array, ring_items: Array, gear_items: Array, realm_idx: int, lv := -1, xp := 0.0) -> Dictionary:
	var d := data()
	var res := {"stashed": 0, "sold": 0, "sold_value": 0, "lost_gear": 0, "ident": 0, "kept": 0, "lost_unid": 0}
	# 联机撤离只认服务端结算回执，客户端战利品不得触发旧入仓或装备修正。
	if _remote_mode:
		return res
	d["ring"] = ring_items.duplicate(true)
	d["realm"] = maxi(int(d.get("realm", 0)), clampi(realm_idx, 0, Prog.REALMS - 1))
	if lv > 0:
		d["lv"] = lv
		d["xp"] = xp
	var st: Dictionary = d["stats"]
	if ok:
		d["gear"] = gear_items.duplicate(true)
		var s: Array = d["stash"]
		for it: Dictionary in bag:
			if pill_value(it) >= 0:
				d["lingshi"] = int(d["lingshi"]) + pill_value(it)      # 2026-12-04：老版本掉的丹不入库，折灵石
				res["sold"] = int(res["sold"]) + 1
				res["sold_value"] = int(res["sold_value"]) + pill_value(it)
			elif stash_fits(it, 1, s):
				var keep := it.duplicate(true)
				Items.rename_old(keep)      # 2026-12-10：联机里老版本掉出来的灵草 / 灵材，入库时改成新名字
				if Gear.is_gear(keep):
					Gear.fix(keep, int(d.get("lv", 1)))      # 联机里老版本掉出来的法宝也换成新装备
					if Gear.unid(keep) and Gear.q_of(keep) <= Gear.D.AUTO_IDENT_MAX_Q:
						Gear.identify(keep)      # 普通 / 精良带出来就自动鉴定
						res["ident"] = int(res["ident"]) + 1
				s.append(keep)
				res["stashed"] = int(res["stashed"]) + 1
			else:
				d["lingshi"] = int(d["lingshi"]) + int(it.get("value", 0))
				res["sold"] = int(res["sold"]) + 1
				res["sold_value"] = int(res["sold_value"]) + int(it.get("value", 0))
		st["out"] = int(st.get("out", 0)) + 1
		var v := 0
		for it: Dictionary in bag:
			v += int(it.get("value", 0))
		st["best"] = maxi(int(st.get("best", 0)), v)
	else:
		# 2026-12-10 装备：穿着的照旧回到身上；背包里鉴定过的装备（储物戒取出来的、局内换下来的）退回仓库；只丢未鉴定的
		d["gear"] = gear_items.duplicate(true)
		var s2: Array = d["stash"]
		for it: Dictionary in bag:
			if not Gear.is_gear(it):
				continue
			if Gear.unid(it):
				res["lost_unid"] = int(res["lost_unid"]) + 1
			elif stash_fits(it, 1, s2):
				s2.append(it.duplicate(true))
				res["kept"] = int(res["kept"]) + 1
			else:
				d["lingshi"] = int(d["lingshi"]) + int(it.get("value", 0))
		st["dead"] = int(st.get("dead", 0)) + 1
	d["live"] = null
	_tidy_worn()
	save()
	return res


## 局内花信用点（付费阵）：够就扣、返回 true
static func spend(n: int) -> bool:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return false
	if lingshi() < n:
		return false
	data()["lingshi"] = lingshi() - n
	save()
	return true


# ---------- 洞府里的操作（成功返回 ""，失败返回原因）----------
## 2026-11-21 QA BUG-01：一局还没结束（begin_raid 记下的 live 还在：带进去的法宝 / 随身物正在局里）时，洞府里的东西一律不许动。
## 以前载入黑场里能把洞府带进大世界，局内「取下」佩戴的法宝放回仓库 → 结算时局内那份照常写回 → 撤离多出一份、陨落也不丢。
## 局内合法的存档操作只有 spend（付费阵撤离），不受影响。
static func in_raid() -> bool:
	# 远端在房状态不来自本地 live，不为查询状态复制整仓。
	return not _remote_mode and data().get("live") is Dictionary


static func _move(from_key: String, i: int, to_key: String) -> void:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return
	var src: Array = data()[from_key]
	var it: Dictionary = src[i]
	src.remove_at(i)
	(data()[to_key] as Array).append(it)
	save()


static func equip(i: int) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var s := stash()
	if i < 0 or i >= s.size() or str(s[i].get("kind", "")) != "gear":
		return "只有装备能穿戴"
	var it: Dictionary = s[i]
	if Gear.unid(it):
		return "先鉴定才能穿戴"
	if lv() < Gear.ilv(it):
		return "等级不够（要 %d 级）" % Gear.ilv(it)
	# 2026-12-10：一个部位一件，同部位的换下来放回仓库原来的位置
	var j := worn_index(Gear.slot_of(it))
	s.remove_at(i)
	if j >= 0:
		var old: Dictionary = gear()[j]
		gear().remove_at(j)
		s.insert(i, old)
	gear().append(it)
	_tidy_worn()
	save()
	return ""


## 身上 slot 部位的那件在 gear() 里的下标；没穿 = -1
static func worn_index(slot: String) -> int:
	var g := gear()
	for i in g.size():
		if g[i] is Dictionary and Gear.slot_of(g[i]) == slot:
			return i
	return -1


## 身上 slot 部位的那件（没穿 = 空字典）
static func worn(slot: String) -> Dictionary:
	var j := worn_index(slot)
	return gear()[j] if j >= 0 else {}


static func lv() -> int:
	# 远端无本人快照时沿用 0 标记，不能用本地新号级别代替。
	return int(_field("lv", 0 if _remote_mode else 1))


## 身上的装备按部位排好；同部位多出来的（老存档迁移、坏数据）挪回仓库；未鉴定的不该穿着，也挪回去
static func _tidy_worn() -> void:
	if not (_d.get("gear") is Array):
		return
	var g: Array = _d["gear"]
	var seen := {}
	var keep: Array = []
	for it: Variant in g:
		if not (it is Dictionary) or not Gear.is_gear(it):
			continue
		var sl := Gear.slot_of(it)
		if seen.has(sl) or Gear.unid(it):
			(_d["stash"] as Array).append(it)
			continue
		seen[sl] = true
		keep.append(it)
	keep.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Gear.slot_index(a) < Gear.slot_index(b))
	_d["gear"] = keep


static func unequip(i: int) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	if i < 0 or i >= gear().size():
		return "没有这件"
	if not stash_fits(gear()[i]):
		return "背包满了"
	_move("gear", i, "stash")
	return ""


static func pack(i: int) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var s := stash()
	if i < 0 or i >= s.size():
		return "没有这件"
	if str(s[i].get("kind", "")) != "tool":
		return "随身只带道具"
	if carry().size() >= CARRY_SLOTS:
		return "随身最多带 %d 件" % CARRY_SLOTS
	_move("stash", i, "carry")
	return ""


static func unpack(i: int) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	if i < 0 or i >= carry().size():
		return "没有这件"
	if not stash_fits(carry()[i]):
		return "背包满了"
	_move("carry", i, "stash")
	return ""


static func to_ring(i: int) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var s := stash()
	if i < 0 or i >= s.size():
		return "没有这件"
	if Items.slots_used(ring()) + Items.size_of(s[i]) > ring_cap():
		return "储物戒放不下（%d 格）" % ring_cap()
	_move("stash", i, "ring")
	return ""


static func from_ring(i: int) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	if i < 0 or i >= ring().size():
		return "没有这件"
	if not stash_fits(ring()[i]):
		return "背包满了"
	_move("ring", i, "stash")
	return ""


static func sell(i: int) -> int:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return 0
	if in_raid():
		return 0
	var s := stash()
	if i < 0 or i >= s.size() or Gear.locked(s[i]):
		return 0
	var v := int(s[i].get("value", 0))
	s.remove_at(i)
	data()["lingshi"] = lingshi() + v
	save()
	return v


## 一键出售：普通装备和所有能晶（异植另在商店卖）。返回 [件数, 信用点]
static func sell_junk() -> Array:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return [0, 0]
	if in_raid():
		return [0, 0]
	var s := stash()
	var n := 0
	var v := 0
	var i := s.size() - 1
	while i >= 0:
		var it: Dictionary = s[i]
		var k := str(it.get("kind", ""))
		if (k == "gear" and int(it.get("tier", 0)) == 0 and not Gear.locked(it)) or k == "mat":
			v += int(it.get("value", 0))
			n += 1
			s.remove_at(i)
		i -= 1
	data()["lingshi"] = lingshi() + v
	save()
	return [n, v]


static func buy(good: Dictionary) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var price := int(good["price"])
	if lingshi() < price:
		return "信用点不够（要 %d）" % price
	if not stash_fits(good["item"]):
		return "背包满了"
	data()["lingshi"] = lingshi() - price
	var nw := (good["item"] as Dictionary).duplicate(true)
	if Gear.is_gear(nw):
		nw["uid"] = Gear.new_uid()      # 2026-12-10：同一个货架买两次别同号
		Gear.identify(nw)               # 坊市的散件买下就鉴定好
	stash().append(nw)
	save()
	return ""


static func ring_next_price() -> int:
	return Econ.ring_price(ring_cap())


static func upgrade_ring() -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var p := ring_next_price()
	if p < 0:
		return "储物戒已经最大"
	if lingshi() < p:
		return "信用点不够（要 %d）" % p
	data()["lingshi"] = lingshi() - p
	data()["ring_cap"] = ring_cap() + 1
	save()
	return ""


## 本机存档的仓库扩容，规则和服务端一样
static func upgrade_stash() -> String:
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var p := Econ.stash_price(stash_cap())
	if p < 0:
		return "背包已经扩到最大"
	if lingshi() < p:
		return "还差 %d 信用点" % (p - lingshi())
	data()["lingshi"] = lingshi() - p
	data()["stash_cap"] = stash_cap() + int(Econ.ECON.STASH_STEP)
	save()
	return ""


## 仓库里某样东西有几件（按名字）
static func count(item_name: String) -> int:
	var n := 0
	for it: Dictionary in stash():
		if str(it.get("name", "")) == item_name:
			n += 1
	return n


## 散修行囊：穷到身上、仓库都没有法宝、灵石也见底时，白给一份凡品家当，免得一直空手
static func kit_ok() -> bool:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return false
	if lingshi() >= KIT_LINE or not gear().is_empty():
		return false
	for it: Dictionary in stash():
		if str(it.get("kind", "")) == "gear":
			return false
	return true


static func take_kit() -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	if not kit_ok():
		return "家底还够，不必领"
	# 2026-12-10 装备：一枚徽章 + 一副手套（普通、鉴定好、装备等级 = 现在的等级）
	gear().append(Items.gear(0, 0, -1, lv(), true))
	gear().append(Items.gear(0, 1, -1, lv(), true))
	_tidy_worn()
	save()
	return ""


# ---------- 装备：鉴定 / 强化 / 上锁（2026-12-10，规则见 scripts/gear/gear.gd）----------

## 找 key（stash / gear）里 uid 这件的下标；没有 = -1
static func find_uid(key: String, uid: String) -> int:
	var l: Array = data()[key]
	for i in l.size():
		if l[i] is Dictionary and str((l[i] as Dictionary).get("uid", "")) == uid:
			return i
	return -1


## 鉴定仓库第 i 件：花灵石（普通 / 精良不要钱）
static func identify(i: int) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var s := stash()
	if i < 0 or i >= s.size() or not Gear.is_gear(s[i]) or not Gear.unid(s[i]):
		return "这件不用鉴定"
	var c := Gear.ident_cost(s[i])
	if lingshi() < c:
		return "信用点不够（要 %d）" % c
	data()["lingshi"] = lingshi() - c
	Gear.identify(s[i])
	save()
	return ""


## 仓库里所有未鉴定的一共要花多少、几件：[件数, 价钱]
static func identify_all_cost() -> Array:
	var n := 0
	var c := 0
	for it: Variant in stash():
		if it is Dictionary and Gear.is_gear(it) and Gear.unid(it):
			n += 1
			c += Gear.ident_cost(it)
	return [n, c]


## 一键鉴定：钱够就全鉴定。返回 "" 或原因
static func identify_all() -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	if in_raid():
		return RAID_LOCK
	var ac := identify_all_cost()
	if int(ac[0]) == 0:
		return "没有要鉴定的"
	if lingshi() < int(ac[1]):
		return "信用点不够（要 %d）" % int(ac[1])
	data()["lingshi"] = lingshi() - int(ac[1])
	for it: Variant in stash():
		if it is Dictionary and Gear.is_gear(it) and Gear.unid(it):
			Gear.identify(it)
	save()
	return ""


## 上锁 / 解锁（key = stash / gear）
static func set_lock(key: String, i: int, on: bool) -> String:
	# 联机只认账号事务，旧入口不得自行修改资产或回报成功。
	if _remote_mode:
		return REMOTE_LOCK
	var l: Array = data()[key]
	if i < 0 or i >= l.size() or not Gear.is_gear(l[i]):
		return "没有这件"
	(l[i] as Dictionary)["lk"] = on
	save()
	return ""


## 强化预览：key / i 那件吃掉仓库里 feed（下标数组）。返回 {exp, cost, to, err}
static func enhance_preview(key: String, i: int, feed: Array) -> Dictionary:
	var out := {"exp": 0, "cost": 0, "to": 0, "err": ""}
	var l: Array = data()[key]
	if i < 0 or i >= l.size() or not Gear.is_gear(l[i]):
		out["err"] = "没有这件"
		return out
	var tg: Dictionary = l[i]
	out["to"] = Gear.lv(tg)
	if Gear.unid(tg):
		out["err"] = "先鉴定"
		return out
	if Gear.lv(tg) >= Gear.max_lv(tg):
		out["err"] = "已经满级"
		return out
	var e := 0
	for v: Variant in feed:
		var j := int(v)
		if j >= 0 and j < stash().size() and Gear.is_gear(stash()[j]) and not (key == "stash" and j == i):
			e += Gear.fodder_exp(stash()[j])
	var probe := tg.duplicate(true)
	Gear.add_exp(probe, e, RandomNumberGenerator.new())
	out["exp"] = e
	out["cost"] = Gear.feed_cost(e, Gear.ilv(tg))
	out["to"] = Gear.lv(probe)
	return out


## 一键挑材料（到下一个副词条成长点）：返回仓库下标数组
static func enhance_auto(key: String, i: int) -> Array:
	var l: Array = data()[key]
	if i < 0 or i >= l.size() or not Gear.is_gear(l[i]):
		return []
	return Gear.auto_feed(l[i], stash())["idx"]


## 强化：吃掉仓库里 feed 那几件（上锁的、目标自己跳过），花灵石。返回 {err, evs: 副词条成长事件, from, to}
static func enhance(key: String, i: int, feed: Array) -> Dictionary:
	var out := {"err": "", "evs": [], "from": 0, "to": 0}
	# 远端强化必须等服务端处理，不能在客户端预扣材料。
	if _remote_mode:
		out["err"] = REMOTE_LOCK
		return out
	if in_raid():
		out["err"] = RAID_LOCK
		return out
	var pv := enhance_preview(key, i, feed)
	if str(pv["err"]) != "":
		out["err"] = pv["err"]
		return out
	if int(pv["exp"]) <= 0:
		out["err"] = "先选材料"
		return out
	if lingshi() < int(pv["cost"]):
		out["err"] = "信用点不够（要 %d）" % int(pv["cost"])
		return out
	var l: Array = data()[key]
	var tg: Dictionary = l[i]
	var tuid := str(tg.get("uid", ""))
	# 从后往前删材料（删前面的会挪下标）
	var idx: Array = []
	for v: Variant in feed:
		var j := int(v)
		if j >= 0 and j < stash().size() and not idx.has(j) and Gear.is_gear(stash()[j]) and not Gear.locked(stash()[j]) \
				and str((stash()[j] as Dictionary).get("uid", "")) != tuid:
			idx.append(j)
	idx.sort()
	idx.reverse()
	var e := 0
	for j: int in idx:
		e += Gear.fodder_exp(stash()[j])
		stash().remove_at(j)
	data()["lingshi"] = lingshi() - Gear.feed_cost(e, Gear.ilv(tg))
	out["from"] = Gear.lv(tg)
	out["evs"] = Gear.add_exp(tg, e)
	out["to"] = Gear.lv(tg)
	save()
	return out
