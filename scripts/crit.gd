extends RefCounted
## 通用暴击（2026-12-14，负责人：「暴击应该是个通用的逻辑，涉及到战斗的地方都需要接入」）。
## 以前暴击只在搜打撤管理器里掷（raid_manager._gear_mult），主城木人 / 刀客 / 两类首领 / 乱斗 / 擂台 / 别人的召唤物都不暴击。
## 现在「掷不掷、乘多少」只在这一个文件里，各处受击结算照下面三种用法接：
##
##   1. 不走搜打撤换算的地方（木人、首领、刀客、乱斗、召唤物、主城陪练）—— 扣血前：
##        dmg = Crit.hit(dmg)                      # 掷一次，暴了就已经乘上
##        Vfx.damage_number(…, {"crit": Crit.take()})   # 取走这一下暴没暴（飘字的样子在 dmg_pop.gd）
##      暴击率 / 暴击伤害读存档里穿着的装备（含人人都有的 5% / 50%，Gear.fx）。
##   2. 搜打撤局内（raid_manager 自己有一份 fx，局内换装会变）—— Crit.roll(率, 伤害) 只掷、返回倍数；
##      挨打的那个（raid_mob / air_foe）算完用 Crit.take() 或直接读 Gear.crit_flag。
##   3. 打真人（擂台 / 局内遇到别的玩家）—— Crit.pvp(点数) / Crit.pvp_fx(fx)，在各自的封顶之前乘；PVP = false 就整个关掉。
##
## 「这一下暴没暴」记在 Gear.crit_flag 上（沿用 12-10 装备系统的那面旗，gear_raid_test 也读它）。
## 自检：带任何自检开关跑（Profile.test_mode）时第 1 / 3 种默认不掷——别人的自检按固定伤害断言血量，不能让 5% 的随机把它们弄得时过时不过；
##   要看暴击加 `--crit=always`（每下都暴）/ `--crit=roll`（照常掷）/ `--crit=never`（哪里都不暴，含局内）。
## 旧的服务端模拟（Profile.is_remote() 且 RoomMode 关着）：暴击由服务端统一掷，本文件的掷点函数一律原样返回、不置旗，伤害以服务端为准；野外图在本机打（NET-01），照单机掷；
##   暴击飘字只看服务端 DAMAGE 事件的 crit 标记，不读 Gear.crit_flag。
## 故意不写 class_name：用 preload 引用。

const Gear := preload("res://scripts/gear/gear.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const RoomMode := preload("res://scripts/net_v2/room_mode.gd")

## 打真人也暴击（12-10 装备系统原来写的是「PvP 不暴击」；12-14 负责人要求所有战斗都接。乘在各自的单下封顶之前，想关改这里）
const PVP := true
const TTL_MS := 500        # 身上装备的暴击属性多久重读一次（换装只在局外，半秒足够）

static var mode := -2      # -2 还没看命令行 / -1 照常掷 / 0 一定不暴 / 1 一定暴
static var quiet := false  # 自检里默认不掷（只管第 1 / 3 种）
static var n_roll := 0     # 自检用：掷了几次、暴了几次
static var n_crit := 0
static var _rate := 0.0
static var _mult := 0.0
static var _at := -1000000
static var _f := -1
static var _key := 0
static var _last := false


static func _mode() -> int:
	if mode == -2:
		mode = -1
		quiet = Profile.test_mode()
		for a: String in OS.get_cmdline_user_args():
			if a == "--crit=always":
				mode = 1
				quiet = false
			elif a == "--crit=never":
				mode = 0
			elif a == "--crit=roll":
				quiet = false
	return mode


## 主角现在的 [暴击率, 暴击伤害]（存档里穿着的装备 + 基础值）
static func stats() -> Array:
	var now := Time.get_ticks_msec()
	if now - _at >= TTL_MS:
		_at = now
		var fx: Dictionary = Gear.fx(Profile.gear(), Profile.lv())
		_rate = float(fx.get("crit_rate", 0.0))
		_mult = float(fx.get("crit_dmg", 0.0))
	return [_rate, _mult]


## 只掷：rate 暴击率、mult 暴击伤害（0.5 = 多打五成）。返回伤害倍数；暴了就把 Gear.crit_flag 置上（不负责先清）
static func roll(rate: float, mult: float) -> float:
	if Profile.is_remote() and not (RoomMode.on or RoomMode.local_hits):
		return 1.0      # 旧的服务端模拟已经掷过，本地再乘就是重复放大（--crit=always 也不例外）；野外图本机打，照掷
	var m := _mode()
	n_roll += 1
	if m == 0 or (m < 0 and randf() >= rate):
		return 1.0
	n_crit += 1
	Gear.crit_flag = true
	return 1.0 + mult


## 主角打出的一下 raw：掷一次，返回乘过的伤害。key ≠ 0 时同一帧同一个 key 只掷一次
## （一招扫到首领的好几个部位、只算最重的那处：每个部位各掷一次等于白多了几次机会）
static func hit(raw: float, key := 0) -> float:
	Gear.crit_flag = false
	if raw <= 0.0 or Profile.is_remote() and not (RoomMode.on or RoomMode.local_hits):
		return raw      # 联机也不走同帧复用，避免绑定前那一帧的暴击带进来
	_mode()
	if quiet:
		return raw
	var f := Engine.get_process_frames()
	if key != 0 and key == _key and f == _f:
		Gear.crit_flag = _last
		return raw * (1.0 + _mult) if _last else raw
	stats()
	var k := roll(_rate, _mult)
	_key = key
	_f = f
	_last = Gear.crit_flag
	return raw * k


## 打真人的一下（已经折成对方气血条上的点数）：在调用方自己的封顶之前乘
static func pvp(pts: float) -> float:
	if not PVP:
		Gear.crit_flag = false
		return pts
	return hit(pts)


## 同上，局内用管理器自己的那份 fx
static func pvp_fx(pts: float, fx: Dictionary) -> float:
	Gear.crit_flag = false
	if not PVP or pts <= 0.0:
		return pts
	_mode()
	if quiet:
		return pts
	return pts * roll(float(fx.get("crit_rate", 0.0)), float(fx.get("crit_dmg", 0.0)))


## 取走「刚才那一下暴没暴」（取完就清，免得带到下一下）
static func take() -> bool:
	var c := Gear.crit_flag
	Gear.crit_flag = false
	return c


## 这一下是不是本机主角打的。from 认不出来（空 / 法术弹体之类）按主角算；明确是别的战斗体（召唤物 / 灵宠 / AI 修士 / 野怪）才不算
static func mine(from: Variant) -> bool:
	if from == null or not is_instance_valid(from) or not (from is Node):
		return true
	var n := from as Node
	if n.is_in_group("player"):
		return true
	return not (n.has_method("is_combatant") or n.is_in_group("combatants") or n.is_in_group("air_foes") or n.is_in_group("enemies"))
