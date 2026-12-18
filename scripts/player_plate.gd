extends Control
## 玩家状态条（hud.gd 建；主城、大世界、所有关卡一样，手机 / 电脑一样，摆在屏幕底部正中）。
## 2026-12-17 负责人：「主城的ui也改为跟游戏内一样的，统一样式，把老的代码删掉」——左上角那块老玩家牌（头像小摄影棚、
##   斜切底片、境界签、战力、斜切气血 / 灵力 / 修为条）整块删了。画面全在 vivid/status_strip.gd（圆润描边细条：
##   等级章 + 修为细弧 / 气血 / 灵力 / 手里武器的经验），这里只管取数、每帧 feed 给它。
## 数据：大世界里取 raid_manager.gd 的局内等级（raid_hud.gd 进图时把它的 mgr 交给 raid），主城取洞府存档。
## 修为显示追着真数走：杀怪的修为当场记上，但飘字（xp_pop）还没飞进身体的那部分先不算；跨级先涨满再翻（lvups_shown +1）。
## 气血显示的是折算后的数（上限随修为等级涨，和 raid_manager.gd 的 to_player 一个口径），血条本身还是 0~100。
## 故意不写 class_name：用 preload 引用。

const CS := preload("res://scripts/combat_stats.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const AirCaster := preload("res://scripts/air_caster.gd")
const Prog := preload("res://scripts/progression.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const StatusStrip := preload("res://scripts/vivid/status_strip.gd")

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


## 战力：公式在 combat_stats.gd（只是给玩家看的总分，不参与结算）
static func power(realm_idx: int, lv: int, fx: Dictionary) -> float:
	return CS.power(realm_idx, lv, fx)


static func hp_cap(lv: int) -> int:
	return int(round(CS.hp(lv)))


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


## 每帧由 hud.gd 调
func refresh(p: Player) -> void:
	var idx := p.realm_idx
	var lv := 1
	var blv := -1                       # 修为条显示用的（扣掉还在飞的飘字）
	var bk := 0.0
	if is_instance_valid(raid):
		lv = int(raid.lv)
		# 2026-12-04：杀怪的修为当场就记上了，但飘字还没飞进身体的那部分先不算：往回退到「已经飞进来的」那一刻
		var back := maxf(float(raid.insight) - float(raid.insight_shown), 0.0)
		var xp_abs := float(raid.xp) - back
		blv = lv
		while xp_abs < 0.0 and blv > 1:
			blv -= 1
			xp_abs += Prog.xp_need(blv)
		bk = clampf(maxf(xp_abs, 0.0) / maxf(Prog.xp_need(blv), 1.0), 0.0, 1.0)
	else:
		# 主城：修为在洞府存档里，半秒读一次就够（换了境界立刻读）
		_hall_t -= get_process_delta_time()
		if _hall_t <= 0.0 or idx != _hall_idx:
			_hall_t = 0.5
			_hall_idx = idx
			var c := Profile.cult(idx)
			var hl := int(c[0])
			_hall = [hl, clampf(float(c[1]) / maxf(Prog.xp_need(hl), 1.0), 0.0, 1.0)]
		lv = int(_hall[0])
		blv = lv
		bk = float(_hall[1])
	_tick_xp(blv, bk, get_process_delta_time())
	_lv = _d_lv if _d_lv > 0 else lv
	_d_need = maxf(Prog.xp_need(_lv), 1.0)
	var ring := 1.0 if lv >= Prog.MAX_LV else _d_k      # 满级：外圈一整圈
	var hp_k := clampf(p.melee.hp_ratio(), 0.0, 1.0)
	var hp_max := hp_cap(lv)
	var hp_t := "%s / %s" % [NumFmt.fmt(ceilf(hp_k * float(hp_max))), NumFmt.fmt(float(hp_max))]
	var mp_t := "%d/%d" % [int(roundf(CS.mp_shown(idx, p.mp))), int(roundf(CS.mp_shown(idx, p.mp_max())))]      # 内部按灵力单位，显示按境界的 60 ~ 300
	var mp_low := p.st == Player.St.AIR and p.mp < AirCaster.MP_START
	var w := str(p.weapon) if str(p.weapon) != "" else "fist"
	_strip.call("feed", hp_k, hp_t, p.mp / maxf(p.mp_max(), 1.0), mp_t, mp_low, _lv, ring, w)
