extends Control
## 玩家状态条（hud.gd 建；主城、大世界、所有关卡一样，手机 / 电脑一样，摆在屏幕底部正中）。
## 2026-12-17 负责人：「主城的ui也改为跟游戏内一样的，统一样式，把老的代码删掉」——左上角那块老玩家牌（头像小摄影棚、
##   斜切底片、境界签、战力、斜切气血 / 灵力 / 修为条）整块删了。画面全在 vivid/status_strip.gd（圆润描边细条：
##   等级章 + 修为细弧 / 气血 / 灵力 / 手里武器的经验），这里只管取数、每帧 feed 给它。
## 数据：大世界里取 raid_manager.gd 的局内等级（raid_hud.gd 进图时把它的 mgr 交给 raid），主城取洞府存档。
## 修为显示追着真数走：杀怪的修为当场记上，但飘字（xp_pop）还没飞进身体的那部分先不算；跨级先涨满再翻（lvups_shown +1）。
## 气血显示的是折算后的数：等级的气血 × (1 + 身上装备加的气血)，和备战页「气血」那行同一个数；血条本身还是 0~100。
## 故意不写 class_name：用 preload 引用。

const CS := preload("res://scripts/combat_stats.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const AirCaster := preload("res://scripts/air_caster.gd")
const Prog := preload("res://scripts/progression.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const StatusStrip := preload("res://scripts/vivid/status_strip.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")

const GROUP := "player_plate"
const BOT_SIZE := Vector2(600.0, 92.0)
const BOT_AWK := Rect2(50.0, 2.0, 336.0, 16.0)      # 觉醒条的位置（hud.gd 照这个摆，在气血条正上方、和它左右对齐）

var font: Font
var raid: Node3D = null                # 大世界里：raid_manager.gd（已释放的要用 is_instance_valid 判）
var bottom := true                     # 一直是底部状态条（自检读它）
var lvups_shown := 0                   # 自检用：条上翻过几次级

var _strip: Control
var _lv := 1                           # 条上显示的修为等级（跨级动画时 = _d_lv）
var _d_lv := -1                        # 显示的等级 / 这一级进度（追着真数走）
var _d_k := 0.0
var _d_need := 1.0                    # 显示的那一级要多少修为（自检拿 _d_k × _d_need 换成绝对数）
var _hall_t := 0.0
var _hall := [1, 0.0]                  # 主城里隔一会儿才读一次存档：[修为等级, 这一级的进度]
var _hall_idx := -1
var _gear_hp := 0.0                    # 身上的装备加几成气血
var _gear_t := 0.0
var _gear_lv := 0                      # 按几级算的（固定值词条按等级折）
var _gear_sig := 0                     # 上次算的是哪一份、第几版，没变不重算
var _hp_n := Vector2(-1.0, -1.0)
var _hp_t := ""
var _mp_n := Vector2i(-1, -1)
var _mp_t := ""
var _fed := []                         # 上次 feed 时的全部输入（见 _same_feed）
static var _pf182_base: bool = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())


## 战力：公式在 combat_stats.gd（只是给玩家看的总分，不参与结算）
static func power(realm_idx: int, lv: int, fx: Dictionary) -> float:
	return CS.power(realm_idx, lv, fx)


func _ready() -> void:
	add_to_group(GROUP)
	size = BOT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip = StatusStrip.new()
	_strip.size = BOT_SIZE
	add_child(_strip)


## 飘字飞进身体那一下（insight_fx.gd 调）：等级章外圈亮一下
func xp_pulse(col: Color) -> void:
	if _strip != null:
		_strip.call("pulse", col)


## 显示的数追着 (lv, k) 走：涨 = 快追；跨级 = 先涨满、再从 0 起；掉 / 跳太多 = 直接对齐
func _tick_xp(lv: int, k: float, dt: float) -> void:
	k = clampf(k, 0.0, 1.0)
	if _d_lv < 0 or lv < _d_lv or lv > _d_lv + 3:
		_d_lv = lv
		_d_k = k
	elif lv > _d_lv:
		_d_k = minf(_d_k + maxf((1.0 - _d_k) * (1.0 - exp(-10.0 * dt)), 1.6 * dt), 1.0)
		if _d_k >= 0.995:
			_d_lv += 1
			_d_k = 0.0
			lvups_shown += 1
	elif k > _d_k:
		_d_k = minf(_d_k + maxf((k - _d_k) * (1.0 - exp(-9.0 * dt)), 0.05 * dt), k)
	else:
		_d_k = k


## PF-182：站着不动时条上的数一样都没变，feed 里却要为武器经验抄两遍服务端档案。
## 输入全同、武器经验的两个来源（本人确认档的版本、本机预测）也没变就不用再喂；单机的档案没有版本号，照旧每次喂。
## 灵力见底时灵力条按时间闪，不走这里
func _same_feed(now: Array, weapon: String) -> bool:
	var acts: Object = Profile.remote_actions()
	if _pf182_base or acts == null or not Profile.is_remote():
		_fed = []
		return false
	now.append(int(acts.call("view_revision")))
	now.append(hash(WX._pred.get(weapon)))
	now.append(Time.get_ticks_msec() >> 10)      # 换号后版本号可能正好相同，约一秒照喂一次兜底
	if now == _fed:
		return true
	_fed = now
	return false


## 装备加的气血：半秒看一次，升级当场看。连服务端时先认版本，没变就不算；单机的档案没有版本号，每次看都算一遍
func _tick_gear(lv: int, dt: float) -> void:
	_gear_t -= dt
	if _gear_t > 0.0 and lv == _gear_lv:
		return
	_gear_t = 0.5
	var acts: Object = Profile.remote_actions()
	var pack: Object = _room_pack() if acts != null else null
	var sig := 0
	if pack != null:
		sig = hash([pack.get_instance_id(), pack.get("rev"), lv])
	elif acts != null:
		sig = hash([acts.get_instance_id(), acts.call("view_installs"), lv])
	if sig != 0 and sig == _gear_sig:
		return
	_gear_sig = sig
	_gear_lv = lv
	var worn: Array = pack.get("gear") if pack != null else (raid.get("gear") if is_instance_valid(raid) else Profile.gear())
	_gear_hp = float(Gear.fx(worn, lv)["hp"])


## 连服务端的局内背包（net_v2/raid_bag.gd 的 Pack），没进局、还没收到就是 null。
## 局里换的装备撤离时才写进账号，在那之前身上是哪几件只有它知道
func _room_pack() -> Object:
	var main := get_tree().current_scene
	var level: Variant = main.get("level") if main != null else null
	var view: Variant = (level as Node).get("_raid_view") if is_instance_valid(level) else null
	var bag: Variant = (view as Node).get("_bag_ui") if is_instance_valid(view) else null
	var pack: Variant = (bag as Node).get("mgr") if is_instance_valid(bag) else null
	return pack if is_instance_valid(pack) and int((pack as Node).get("rev")) > 0 else null


## 每帧由 hud.gd 调
func refresh(p: Player, dt: float) -> void:
	var idx := p.realm_idx
	var lv := 1
	var blv := -1                       # 修为条显示用的（扣掉还在飞的飘字）
	var bk := 0.0
	if is_instance_valid(raid):
		lv = int(raid.lv)
		# 2026-12-04：杀怪的修为当场就记上了，但飘字还没飞进身体的那部分先不算：往回退到「已经飞进来的」那一刻
		var back := maxf(float(raid.insight) - float(raid.insight_shown), 0.0)
		if raid.has_method("xp_pending"):
			back = maxf(back - float(raid.call("xp_pending")), 0.0)      # 联机：服务端还没记上的那份 xp 里也没有，别扣两次
		var xp_abs := float(raid.xp) - back
		blv = lv
		while xp_abs < 0.0 and blv > 1 and lv < Prog.MAX_LV:      # 满级不再记修为，飞着的那份扣了会闪成 89
			blv -= 1
			xp_abs += Prog.xp_need(blv)
		bk = clampf(maxf(xp_abs, 0.0) / maxf(Prog.xp_need(blv), 1.0), 0.0, 1.0)
	else:
		# 主城：修为在洞府存档里，半秒读一次就够（换了境界立刻读）
		_hall_t -= dt
		if _hall_t <= 0.0 or idx != _hall_idx:
			_hall_t = 0.5
			_hall_idx = idx
			var c := Profile.cult(idx)
			var hl := int(c[0])
			_hall = [hl, clampf(float(c[1]) / maxf(Prog.xp_need(hl), 1.0), 0.0, 1.0)]
		lv = int(_hall[0])
		blv = lv
		bk = float(_hall[1])
	_tick_xp(blv, bk, dt)
	_lv = _d_lv if _d_lv > 0 else lv
	_d_need = maxf(Prog.xp_need(_lv), 1.0)
	var ring := 1.0 if lv >= Prog.MAX_LV else _d_k      # 满级：外圈一整圈
	var hp_k := clampf(p.melee.hp_ratio(), 0.0, 1.0)
	_tick_gear(lv, dt)
	var hp_max := CS.hp(lv) * (1.0 + _gear_hp)
	var hp_now := ceilf(hp_k * hp_max) if hp_k < 1.0 else hp_max
	# 显示的整数没变就不重拼
	var hp_n := Vector2(hp_now, hp_max)
	if hp_n != _hp_n:
		_hp_n = hp_n
		_hp_t = "%s / %s" % [NumFmt.fmt(hp_now), NumFmt.fmt(hp_max)]
	var mp_n := Vector2i(int(roundf(CS.mp_shown(idx, p.mp))), int(roundf(CS.mp_shown(idx, p.mp_max()))))      # 内部按灵力单位，显示按境界的 60 ~ 300
	if mp_n != _mp_n:
		_mp_n = mp_n
		_mp_t = "%d/%d" % [mp_n.x, mp_n.y]
	var mp_low := p.st == Player.St.AIR and p.mp < AirCaster.MP_START
	var w := str(p.weapon) if str(p.weapon) != "" else "fist"
	var mp_k := p.mp / maxf(p.mp_max(), 1.0)
	if mp_low:
		_fed = []
	elif _same_feed([hp_k, _hp_t, mp_k, _mp_t, _lv, ring, w], w):
		return
	_strip.call("feed", hp_k, _hp_t, mp_k, _mp_t, mp_low, _lv, ring, w)
