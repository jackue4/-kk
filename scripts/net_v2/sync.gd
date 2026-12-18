extends RefCounted
## 房间桥已经验证二进制布局。这里仍核对本轮可见性和实际显示步，不能从战斗事件或实体编号补造出生号。

signal notice(event: Dictionary)
# 起手包真正送出去了。走位从这一刻算，房间那边的招式时钟也从这一包算。
signal sent_out(skill: int, direction: Vector3)

const PLAYERS := 40
const ACTORS := PLAYERS + 900
const BOLTS := 400
const U32 := 0xffffffff
const SAFE_INT := 9007199254740991
# cast_input.ts 按两名英雄、二十九份传承各八槽编号。拳「日曜」普通四槽在前、觉醒四槽在后，目标和命中全部由房间取。
const HEAT := 1
const BLITZ := 2
const BREATH := 3
const CLAP := 4
const RAY := 5
const FLURRY := 6
const BOOM := 7
const SUN := 8
# 剑「新苍鸿」排在拳后面，同样普通四槽在前、觉醒四槽在后。
const QI := 9
const SHIELD := 10
const DROP := 11
const SEA := 12
const QI_AWAKE := 13
const DOMAIN := 14
const RIFT := 15
const GATE := 16
const SWORD := 1 + (2 + 29) * 8
# 普攻排在十个法诀槽后面，每名英雄八个：普通四段在前、觉醒四段在后。上行只报第一段，打到第几段看回执。
const ATTACK_FIST := SWORD + 10
const ATTACK_SWORD := ATTACK_FIST + 8
const AWAKEN := ATTACK_SWORD + 8
# 俯冲砸地只有下行，伤害回执用它区分，没有对应的按键。
const SLAM := AWAKEN + 1
# 第 277 号只有本人上行，不能放进通用出招白名单，也没有公开技能回执。
const TRANSFORM := SLAM + 1
# 两种按住都无目标，仅本人状态回报。技能下行仍止于砸地。
const GATHER_KEY := TRANSFORM + 1
const GUARD_KEY := GATHER_KEY + 1
# 只传摇杆方向，不在上行选择第三、四段或判定贴地。
const FIST_UP := GUARD_KEY + 1
const FIST_DOWN := FIST_UP + 1
const SWORD_UP := FIST_DOWN + 1
const SWORD_DOWN := SWORD_UP + 1
# 左右接在旧编号之后，不挪用此前的上下方向值。
const FIST_LEFT := SWORD_DOWN + 1
const FIST_RIGHT := FIST_LEFT + 1
const SWORD_LEFT := FIST_RIGHT + 1
const SWORD_RIGHT := SWORD_LEFT + 1
const DIRECTION_KEYS := {FIST_UP: "up", FIST_DOWN: "down", SWORD_UP: "up", SWORD_DOWN: "down",
		FIST_LEFT: "left", FIST_RIGHT: "right", SWORD_LEFT: "left", SWORD_RIGHT: "right"}
# 协议只编入已可绑定的二十九套。图鉴里还有未实装的占位项，不能用图鉴行号给本命编码。
const INHERITS := [
	"tianyu_jianjue", "baixiao_yufeng", "xuantie_benleiquan", "canghai_mingzhu",
	"yinhun_ling", "jingang_fozhang", "liuxia_fuxianling", "youzhang_shihun",
	"hualong", "luoying_huifeng", "lihuo_hulu", "baiyou_dunxing",
	"liuli_huti", "xukong_sheshi", "zidian_shuangzhan", "jinmang_poxie",
	"feipu_ningshuang", "kumu_huichunyin", "hongxian_tongxin", "tianluo_yinsi",
	"zhusha_pilidan", "feihua_dunying", "rongyan_bengquan", "zhenyue_shanyin",
	"xuanfeng_pogang", "chiji_xuechi", "tayun_bu", "zhuying_feixing", "leishen_zeus",
]
const OWL_Z := 1 + (2 + 1) * 8 + 1
const IRON_Q := 1 + (2 + 2) * 8 + 2
const PALM_E := 1 + (2 + 5) * 8
const PAINT_E := 1 + (2 + 15) * 8
const DRAGON_E := 1 + (2 + 8) * 8
const MIRROR_E := 1 + (2 + 12) * 8
# 段号沿用 riyao_hits.ts 的分区，只供表现分档：持续招按步编号，收尾、冻结、分身各占一段。
const HIT_FINISH := 1000
const HIT_FREEZE := 2000
const HIT_PHANTOM := 4000
# 剑没有冻结，同一段用作反斩，再往后一段是归剑引爆，见 canghong_hits.ts。
const HIT_DETONATE := 3000
# 按住即放、松手即收的招。其余招式一次按键就走完。
# 白枭普通锁猎和金刚普通蓄掌可提前松开，觉醒同键不能松手加速。重按技能仍然重新发按键。
const HOLDS := [HEAT, BREATH, RAY, QI, QI_AWAKE, DRAGON_E, DRAGON_E + 4, MIRROR_E, MIRROR_E + 4,
		OWL_Z, IRON_Q, IRON_Q + 4, PALM_E, PAINT_E, PAINT_E + 4]
# 一次按下就发完的键。英雄四招只报平时那一格，觉醒中放出来的是哪一招由房间定，觉醒招的编号从不上行。
const TAPS := [BLITZ, CLAP, SHIELD, DROP, SEA, SWORD, ATTACK_FIST, ATTACK_SWORD, AWAKEN]
enum Phase { IDLE, STAGING, SENT, HELD, AIMING, RELEASING, WAIT_DISPLAY }
enum Event { REMOVE = 1, EFFECT_START, EFFECT_END, CAST, HIT, DAMAGE, DEATH }

var round_id := 0
var self_id := -1
var render_tick := -1
var phase := Phase.IDLE
var result := ""
var cast_seq := 0
var _life_tick := -1
# 战斗基线只有出生引用。恢复遮挡必须等新一轮本人资源和战斗状态，不能拿普通帧或旧连接回执代替。
var _raid_confirmed := false
# 没有本人状态时旧服不支持独立吃果。装配不等于已变身，恢复时也必须重新取本人状态。
var has_transform := false
var active_inherit := ""
# 本人状态可以早于账号末片到达，只维护一份只读显示对象，不把它用作输入许可。
var inherit_view := preload("res://scripts/net_v2/inherit_view.gd").new()
# 驭龙只从当前本人回执授权，方向采样与出招共享桥但不占技能时钟。
const RIDE_KEY := SWORD_RIGHT + 1
# 旧服无能力位时只发原点按。区分旧键和新键，避免原来的连点或驭龙输入产生自动重击。
const M1_HOLD := RIDE_KEY + 54
const M1_CHANGE := M1_HOLD + 10
const M1_FLASH := M1_CHANGE + 3
const M1_WIND := M1_FLASH + 1
var wind_id := -1
var wind_birth := 0
var wind_until := -1
var flash_ready := false
# 退还只匹配这轮真送出的输入，下一次起手、失焦或强制移动后不能再补闪。
var flash_seq := 0
const M1_DIRS := ["", "up", "down", "left", "right"]
var has_melee_hold := false
# 只认本人本轮明确的硬直或擒拿回执，其余强制轨道不能借用攻、御。
var grip_start := -1
var grip_taps := -1
var toss_phase := -1
var burst := 0.0
var burst_ready := false
var charging := 0
var charge_k := 0.0
var _m1_change := 0
var _m1_sent := 0
# 传承招式正由房间带着本人走。此时仍可出招、转向、按跳和按闪，只是自己不报脚点。
var kit_drive := false
# 传承给的主动移动倍率，站桩和架势为 0。只用来让本机手感与房间限速一致。
var pace := 1.0
# 上一次报出去的摇杆是否为空。空档不重复发，省下上行和起手机会。
var _steer_idle := true
var ride := ""
var ride_yaw := 0.0
var ride_pitch := 0.0
# 本人回执只供当前坐骑取样，旁观者不能由公开标记还原攻键轨道。
var ride_strike: Dictionary = {}
var ride_flame: Dictionary = {}
var _steer_tick := -10
var _steer_pending := 0
# 空字符串为旧服。空闲和动作结束取同一轮的起手号，不能用迟到状态清掉下一次按住。
var focus := ""
var _orphan_focus := 0
# 应用帧与显示帧之间的首按还没有发送号，另存一次意图，不能冒充已确认的持续技。
const FOCUS_PENDING := -1
var _focus_key := 0
var _focus_birth := 0
var _focus_form := ""
var _focus_left := 0.0
# 本人视向空事件先于同段 CAST，按原号和技能关联，不能让上一次连段影响下一拳。
# 追身资格仅出自本轮已发出的普通攻击，迟到的同号状态不能覆盖更晚的起手与受击。
var _swing_seqs: Array[int] = []
var pursuit_seq := 0
var pursuit_id := -1
var pursuit_birth := 0
var pursuit_age := 0.0
var _branch_seq := 0
var _branch_skill := 0
var _branch := ""
# 旁观状态与本人私有回执分离，跨轮清空，不能靠同名玩家解锁自己。
var _peer_tick := -1
var _birth := PackedInt64Array()
var _dead := PackedByteArray()
var _effects := PackedByteArray()
var _latest := -1
var _last_frame := -1
var _ready := false
var _sample := 0
var _sent_after := 0
var _waiting_since := -1
# N-24。仅暂留一个未取样的按键方向。显示确认之前不生成意图、时间戳和发送序号。
var _press_dir := Vector3.ZERO
var _press_deadline := 0
# 持续瞄准只保留本次按住的最后一个方向，抬键和打断均优先。
var _aim_dir := Vector3.ZERO
var _aim_deadline := 0
var _skill := 0
# 待发的那一包是哪个起手，转向和松手不算。
var _out := 0
var _out_dir := Vector3.ZERO
# 快速点按时侧车还没送回实际起手号。只保留本轮按键边沿，不能由客户端猜序号。
var _held_sample := 0
var _released := false
var _hold_render := -1
# 实际按住的毫秒数。一帧卡很久时没法知道键是哪一刻抬的，单帧最多算十分之一秒，不把卡顿算成按住。
var _hold_ms := 0
var _hold_at := 0


func _init() -> void:
	_birth.resize(ACTORS)
	_dead.resize(ACTORS)
	_effects.resize(BOLTS)


# 平时那一格和觉醒那一格差四，回执里是觉醒招也算这次按键的。普攻和觉醒键原样回。
static func _answers(key: int, skill: int) -> bool:
	return skill == key or (key < SWORD and (key - 1) % 8 < 4 and skill == key + 4)


static func _number(value: Variant, limit := U32) -> int:
	# Web 和桌面 JSON 都会把整数读成双精度数。先检查整值再转 64 位，严禁走坐标的单精度数组。
	if not (value is int or value is float):
		return -1
	var n := float(value)
	if not is_finite(n) or n < 0.0 or n > float(limit) or n != floorf(n):
		return -1
	return int(n)


func _finish(reason: String) -> void:
	# 按住键已拿到预留号，取消也要作废，避免迟到抬键误解开下一次按住。
	if phase == Phase.WAIT_DISPLAY and _held_sample > _sample:
		_sample = _held_sample
	_press_dir = Vector3.ZERO
	_press_deadline = 0
	_aim_dir = Vector3.ZERO
	_aim_deadline = 0
	_focus_key = 0
	result = reason
	phase = Phase.IDLE
	_held_sample = 0
	_released = false
	_waiting_since = -1


func _clear_charge() -> void:
	flash_seq = 0
	wind_id = -1
	wind_until = -1
	wind_birth = 0
	flash_ready = false
	has_melee_hold = false
	charging = 0
	charge_k = 0.0
	_m1_change = 0
	_m1_sent = 0


func _end_pursuit() -> void:
	if pursuit_seq > 0:
		_swing_seqs.erase(pursuit_seq)
	pursuit_seq = 0
	pursuit_id = -1
	pursuit_birth = 0
	pursuit_age = 0.0


func cancel() -> void:
	_clear_charge()
	_end_pursuit()
	_swing_seqs.clear()
	_focus_key = 0
	# 同轮切换被拒绝也不能重放切换前的按键，保留递增采样号防止迟到回执撞号。
	if phase != Phase.IDLE:
		_finish("cancelled")
	render_tick = -1


func clear() -> void:
	_clear_charge()
	_end_pursuit()
	_swing_seqs.clear()
	_peer_tick = -1
	_life_tick = -1
	_raid_confirmed = false
	has_transform = false
	active_inherit = ""
	_clear_ride()
	focus = ""
	_orphan_focus = 0
	_branch_seq = 0
	_branch_skill = 0
	_branch = ""
	_finish("")
	round_id = 0
	self_id = -1
	_ready = false
	render_tick = -1
	_latest = -1
	_last_frame = -1
	_sample = 0
	_sent_after = 0
	cast_seq = 0
	_birth.fill(0)
	_dead.fill(0)
	_effects.fill(0)


# 同实体槽可在两个显示步内复用。先在移除或死亡时撤销坐骑授权，不能等下一份低频状态。
func _clear_grip() -> void:
	grip_start = -1
	grip_taps = -1
	toss_phase = -1
	burst_ready = false
	burst = 0.0


func _clear_ride() -> void:
	_clear_grip()
	# 换轮、死亡与本人移出都要立即撤掉旧资源。
	inherit_view.clear()
	kit_drive = false
	pace = 1.0
	_steer_idle = true
	ride = ""
	ride_strike.clear()
	ride_flame.clear()
	_steer_pending = 0
	_steer_tick = -10


func raid_confirmed(rid: int) -> bool:
	return _raid_confirmed and rid > 0 and rid == round_id and self_id >= 0 and _birth[self_id] > 0


# 诀盘走到第几位，-1 表示手里不是法诀或诀链放不出东西。
var fajue_slot := -1

func fajue_cast(transport: RefCounted, direction: Vector3) -> bool:
	if fajue_slot < 0 or fajue_slot > 9:
		return false
	return _begin_cast(transport, SWORD + fajue_slot, direction, false)


# 本人状态由房间独立低频发送。空槽、未觉醒、已陨落都是有效结果，残缺的生命片段不能代替整份恢复。
func raid_state(msg: Dictionary) -> bool:
	for key in ["hp", "mp", "awake", "awaken"]:
		var value: Variant = msg.get(key, 0.0 if key in ["awake", "awaken"] else null)
		if not (value is float or value is int) or not is_finite(value) or value < 0:
			return false
	if msg.hp > 100.0 or msg.get("awaken", 0.0) > 100.0:
		return false
	var previous := _life_tick
	life_state(msg)
	if _life_tick <= previous:
		return false
	_raid_confirmed = true
	var spell: Variant = msg.get("fajue")
	fajue_slot = _number(spell.get("slot"), 9) if spell is Dictionary else -1
	# 通过本人步号和生命检查后才收显示字段。缺字段的旧包不影响原技能协议。
	if has_transform and msg.hp > 0.0 and msg.get("result") == null:
		var fire: Variant = msg.ride.get("fire") if ride == "ready" else null
		inherit_view.receive(msg.get("inheritInfo"), active_inherit, msg.get("awake", 0) > 0, fire, float(msg.mp), INHERITS)
	else:
		inherit_view.clear()
	_pursuit(msg)
	return true


# 下行只给本人追击的目标和起点。移动仍逐步上报，目标退场、换代或服务端已收回时不许回放旧追身。
func _pursuit(msg: Dictionary) -> void:
	var row: Variant = msg.get("pursuit")
	if not row is Dictionary or not known(self_id) or msg.has("forced") or msg.get("result") != null:
		_end_pursuit()
		return
	var seq := _number(row.get("seq"))
	var start := _number(row.get("start"))
	var id := _number(row.get("id"), ACTORS - 1)
	var birth := _number(row.get("incarnation"), SAFE_INT)
	if seq not in _swing_seqs or start < 0 or start > _life_tick or _life_tick - start > 60 \
			or not monster(id) or not matches_birth(id, birth):
		_end_pursuit()
		return
	if seq != pursuit_seq:
		_end_pursuit()
	pursuit_seq = seq
	pursuit_id = id
	pursuit_birth = birth
	pursuit_age = float(_life_tick - start) * 0.05


# 表现字段可缺失，损坏时只忽略该项。限制在本次上座及原招时长内，禁止回放旧一轮的火流。
func _ride_effect(item: Variant, tick: int, start: int, flame: bool) -> void:
	if not item is Dictionary:
		return
	var at := _number(item.get("tick"), tick)
	var kind: Variant = item.get("kind")
	if at < start or not kind is String:
		return
	for field in ["yaw", "pitch"]:
		var value: Variant = item.get(field)
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value):
			return
	if flame:
		if kind not in ["e", "ea", "m1"] or tick - at >= (80 if kind == "ea" else 60 if kind == "e" else 48):
			return
		ride_flame = {"kind": kind, "tick": at, "yaw": item.yaw, "pitch": item.pitch}
	elif kind in ["bite", "lash", "orb"] and tick - at < 4:
		var reach: Variant = item.get("reach")
		if typeof(reach) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(reach):
			return
		if (kind == "orb" and (reach < 10.0 or reach > 75.0)) or (kind != "orb" and reach != 0):
			return
		ride_strike = {"kind": kind, "tick": at, "yaw": item.yaw, "pitch": item.pitch, "reach": reach}


# 同一席位再起时不重复发送出生引用。只有本轮较新的本人血量回执能重新开放输入。
func life_state(msg: Dictionary) -> void:
	if round_id <= 0 or _number(msg.get("recoveryId")) != round_id or self_id < 0 or not _birth[self_id]:
		return
	var tick := _number(msg.get("tick"))
	var hp: Variant = msg.get("hp")
	if tick <= _life_tick or tick < _latest or not (hp is float or hp is int) or not is_finite(hp) or hp < 0:
		return
	_life_tick = tick
	# 能力只从同轮、按步前进的本人回执取得。落地、变身到期或换代后不应复用旧按键。
	var heavy: Variant = msg.get("m1")
	charging = 0
	charge_k = 0.0
	has_melee_hold = hp > 0 and msg.get("result") == null and not msg.has("forced") and (heavy is Dictionary or heavy is bool and heavy)
	if has_melee_hold and heavy is Dictionary:
		var since := _number(heavy.get("start"))
		var power: Variant = heavy.get("k")
		var held := _number(heavy.get("seq"))
		has_melee_hold = held > 0 and since >= 0 and since <= tick and tick - since < 38 \
				and (power is float or power is int) and is_finite(power) and power >= 0.0 and power <= 1.0
		if has_melee_hold:
			charging = held
			charge_k = float(power)
	# 本席上一步有合法击飞才截住闪键，其余情况仍是原移动。重连不能继承未用提示。
	flash_ready = has_melee_hold and charging == 0 and msg.get("flash") == true
	wind_id = -1
	var wind: Variant = msg.get("wind")
	if has_melee_hold and charging == 0 and wind is Dictionary:
		var since := _number(wind.get("start"))
		var until := _number(wind.get("until"))
		var foe := _number(wind.get("id"), ACTORS - 1)
		var birth := _number(wind.get("incarnation"), SAFE_INT)
		if since >= 0 and since <= tick and until >= tick and until <= tick + 8 and monster(foe) and matches_birth(foe, birth):
			wind_id = foe
			wind_birth = birth
			wind_until = until
	var action: Variant = msg.get("focus")
	var seq := _number(msg.get("focusSeq", 0))
	focus = str(action) if action is String and (action == "idle" or (action in ["guard", "gather"] and seq > 0)) and hp > 0.0 and msg.get("result") == null else ""
	_orphan_focus = 0
	if phase in [Phase.SENT, Phase.HELD] and _skill in [GATHER_KEY, GUARD_KEY] and seq == cast_seq:
		if focus in ["guard", "gather"]:
			_resume()
		else:
			_finish("focus-ended")
	elif focus in ["guard", "gather"] and phase == Phase.IDLE:
		# 松手遇到桥忙或积压，等房间确认仍在原动作再补送。不能重发起手。
		_orphan_focus = seq
	var current: Variant = msg.get("inherit")
	has_transform = current is String and (current == "" or current in INHERITS)
	var id := str(current) if has_transform and hp > 0.0 and msg.get("result") == null else ""
	# 同步中被迫回拉的普通角色不能从形态名字猜出自己在骑乘。
	var old_ride := ride
	ride = ""
	ride_strike.clear()
	ride_flame.clear()
	var row: Variant = msg.get("ride")
	var force: Variant = msg.get("forced")
	kit_drive = id != "" and force is Dictionary and force.get("active") == true and force.get("air") == true and force.get("kit") == true
	var rate: Variant = msg.get("pace")
	pace = clampf(float(rate), 0.0, 3.0) if id != "" and typeof(rate) in [TYPE_FLOAT, TYPE_INT] and is_finite(rate) else 1.0
	_clear_grip()
	var units: Variant = msg.get("burst")
	if hp > 0 and msg.get("result") == null and typeof(units) in [TYPE_FLOAT, TYPE_INT] and is_finite(units) and units >= 0.0 and units <= 2.0:
		burst = float(units)
		# 擒拿与对拼、驭龙、追踏互斥。字段冲突时不保留上一包的输入权。
		if force is Dictionary and force.get("active") == true and force.get("air") == true and not msg.has("ride") and not msg.has("brawl") and not force.has("stomp"):
			var start := _number(force.get("start"), tick)
			if start >= 0 and int(force.has("grab")) + int(force.has("toss")) + int(force.has("hurt")) == 1:
				grip_taps = _number(force.get("grab"), 3) if tick - start < 13 else -1
				toss_phase = _number(force.get("toss"), 2) if tick - start < 25 else -1
				if grip_taps >= 0 or toss_phase >= 0 or force.get("hurt") == true:
					grip_start = start
					burst_ready = burst >= 1.0 and toss_phase < 0
	if id == "hualong" and row is Dictionary and force is Dictionary and force.get("active") == true and force.get("air") == true \
			and _number(force.get("start"), tick) >= 0 and row.get("phase") in ["grow", "ready", "shrink"] \
			and typeof(row.get("yaw")) in [TYPE_FLOAT, TYPE_INT] and typeof(row.get("pitch")) in [TYPE_FLOAT, TYPE_INT] \
			and is_finite(row.yaw) and is_finite(row.pitch) and (row.phase == "shrink" or float(msg.get("awake", 0)) > 0.0):
		ride = row.phase
		ride_yaw = row.yaw
		ride_pitch = row.pitch
		if ride == "ready":
			_ride_effect(row.get("strike"), tick, int(force.start), false)
			_ride_effect(row.get("flame"), tick, int(force.start), true)
	if old_ride != ride:
		_steer_pending = 0
		_steer_tick = -10
		if phase != Phase.IDLE:
			_finish("ride-changed")
	if id != active_inherit:
		active_inherit = id
		# H 的龙息同时带入化龙，首次收到生效状态时仍须保留同一口气的抬键凭据。
		var dragon_start := id == "hualong" and _held_sample > 0 and _skill in [DRAGON_E, DRAGON_E + 4]
		if phase != Phase.IDLE and not dragon_start:
			_finish("form-changed")
	if hp <= 0 or msg.get("result") != null:
		_dead[self_id] = 1
		cancel()
	else:
		_dead[self_id] = 0


# 远端再起沿用原出生号，只认本轮同代且不早于最近战斗事件的服务端快照。
func peer_lives(msg: Dictionary) -> void:
	if round_id <= 0 or _number(msg.get("recoveryId")) != round_id:
		return
	var tick := _number(msg.get("tick"))
	if tick <= _peer_tick or tick < _last_frame or not msg.get("rows") is Array:
		return
	_peer_tick = tick
	for row: Dictionary in msg.rows:
		if row.get("kind") != "player" or not row.get("alive") is bool:
			continue
		var id := _number(row.get("id"), PLAYERS - 1)
		if id >= 0 and id != self_id and _birth[id] > 0 and _birth[id] == _number(row.get("incarnation"), SAFE_INT):
			_dead[id] = 0 if row.alive else 1


func known(id: int) -> bool:
	return round_id > 0 and id >= 0 and id < ACTORS and _birth[id] > 0 and _dead[id] == 0


func monster(id: int) -> bool:
	return id >= PLAYERS and known(id)


# 木偶每帧只比对代号，避免给每只怪都分配目标字典。
func matches_birth(id: int, birth: int) -> bool:
	return known(id) and _birth[id] == birth


func actor_reference(id: int) -> Dictionary:
	if not known(id):
		return {}
	return {"id": id, "incarnation": _birth[id]}


func effect_visible(id: int) -> bool:
	return id >= ACTORS and id < ACTORS + BOLTS and _effects[id - ACTORS] != 0


func _rows(header: Dictionary, positions: PackedFloat32Array) -> bool:
	# 引用仅按首见坐标的相对次序出现，普通移动不再携带代次。损坏片整轮关闭，不使用半套视图。
	var actors: Variant = header.get("actors")
	if positions.size() % 4 != 0 or (actors != null and not actors is Array):
		return false
	var count: int = actors.size() if actors is Array else 0
	var index := 0
	for i in range(0, positions.size(), 4):
		# 坐标流已有单精度类型，热路径直接校验整值，不重复装箱再解析为通用消息字段。
		var raw := positions[i]
		if not is_finite(raw) or raw < 0.0 or raw >= ACTORS or raw != floorf(raw):
			return false
		var id := int(raw)
		var row: Variant = actors[index] if index < count else null
		if row is Dictionary and _number(row.get("id"), ACTORS - 1) == id:
			var life := _number(row.get("incarnation"), SAFE_INT)
			if life < 1 or _birth[id] != 0:
				return false
			_birth[id] = life
			_dead[id] = 0
			index += 1
		elif not _birth[id]:
			return false
	return index == count


func baseline(header: Dictionary, positions: PackedFloat32Array) -> bool:
	clear()
	if not header.get("combat") is bool or header.get("combat") != true:
		return false
	round_id = _number(header.get("recoveryId"))
	self_id = _number(header.get("selfEntityId"), PLAYERS - 1)
	_latest = _number(header.get("baselineTick"))
	_sent_after = _number(header.get("lastReceivedInputSeq"))
	if round_id < 1 or self_id < 0 or _latest < 0 or _sent_after < 0 or _number(header.get("tickMs")) != 50 \
			or _number(header.get("entityCount"), ACTORS) * 4 != positions.size() \
			or not _rows(header, positions) or not known(self_id):
		clear()
		return false
	return true


func control(kind: String, header: Dictionary) -> void:
	if kind == "state":
		if header.get("state") == "ready":
			_ready = round_id > 0
		else:
			clear()
	elif kind == "applied" and _ready:
		# 跨片基线的最后一批引用在末片才送出，不能提前按首片时间提交。
		_latest = maxi(_latest, _number(header.get("lastTick")))
	elif kind == "combatRejected" and _number(header.get("recoveryId")) == round_id:
		if _number(header.get("sample")) == _steer_pending and _steer_pending > 0:
			_steer_pending = 0
			return
		if _number(header.get("sample")) == _sample:
			if phase == Phase.AIMING:
				# 这一次瞄准没送出去，光束还在放，等下一次再报。
				_resume()
			elif phase in [Phase.STAGING, Phase.RELEASING]:
				_finish("bridge-rejected")
	elif kind == "game:rejected" and phase == Phase.SENT:
		var reason := str(header.get("reason", ""))
		if reason in ["input-busy", "bad-input", "bad-ack", "stale-input", "combat-unavailable", "movement-unavailable"]:
			_finish(reason)


func _sent(sent: Dictionary, tick: int) -> void:
	# 方向无 CAST，不能把它的发送号分给随后的起手或正在按住的技。
	if _steer_pending > 0 and _number(sent.get("sample")) == _steer_pending:
		_steer_pending = 0
		return
	if phase not in [Phase.STAGING, Phase.AIMING, Phase.RELEASING] or _number(sent.get("sample")) != _sample:
		return
	var seq := _number(sent.get("inputSeq"))
	if seq <= _sent_after:
		return
	_sent_after = seq
	_waiting_since = tick
	var out := _out
	_out = 0
	if phase == Phase.STAGING:
		cast_seq = seq
		flash_seq = seq if _skill == M1_FLASH else 0
		# 雷神和离火换了普攻，必须保留真实发送号等抬键。普通拳剑仍在发出后立刻放开连击。
		if _skill == TRANSFORM:
			# 侧车只确认送出，不在此切换技能。等待同席下一份局内状态确认。
			_finish("transform-sent")
		elif _skill >= M1_HOLD and _skill < M1_CHANGE:
			# 远目标先等松手或转蓄，没有普通 CAST。松手引用实际发送号，不能等待回执才允许释放。
			if _swing_seqs.size() >= 64:
				_swing_seqs.pop_front()
			_swing_seqs.append(seq)
			_resume()
		elif _held_sample == 0 and (_skill in [ATTACK_FIST, ATTACK_SWORD, M1_FLASH] or _skill in DIRECTION_KEYS):
			# 普攻送出去就算完。那一段什么时候打出来看回执，等着它会漏掉后面连点的几下。
			# 上行每步至多一包，只保留覆盖三秒追身窗口的最近输入，连点也不会无限增长。
			if _swing_seqs.size() >= 64:
				_swing_seqs.pop_front()
			_swing_seqs.append(seq)
			_finish("attack-sent")
		else:
			phase = Phase.SENT
	elif phase == Phase.AIMING:
		# 瞄准刷新有自己的发送号，松手仍要引用最初那次起手。
		_resume()
	else:
		# 松手不会再产生起手回执，sent 只说明已发出；伤害和技能结果仍等房间原件。
		_finish("release-sent")
	if out > 0:
		sent_out.emit(out, _out_dir)


func _resume() -> void:
	phase = Phase.HELD
	_waiting_since = -1


# 只有普攻的自指视向能把原收束位借给派生标记。真实伤害、光束、错代和其它奇数都不能开派生。
static func melee_branch(event: Dictionary) -> String:
	var skill := _number(event.get("skill"))
	var bits := _number(event.get("hitIndex"), 65535)
	if skill < ATTACK_FIST or skill >= AWAKEN or bits < 0 \
			or event.get("kind") != Event.HIT or event.get("ok") != false or event.get("claimSeq") != 0 \
			or _number(event.get("castSeq")) <= 0 or _number(event.get("id"), 39) < 0 or event.get("id") != event.get("source") \
			or _number(event.get("incarnation"), SAFE_INT) <= 0 or event.get("incarnation") != event.get("sourceIncarnation"):
		return ""
	# 同代自指的保留值与服务端 BRANCH_SIGHT 对应。连击只占首三段，方向终结只占第四段。
	var slot := (skill - ATTACK_FIST) % 4
	var tag := bits & 255
	if tag == 119:
		return "j" + str(slot + 1) if slot < 3 else ""
	# 反击只有服务端确认的首段可播，不能从旧号或客户端追身预演获得。
	if tag == 105 or tag == 103:
		return ("counter" if tag == 105 else "stomp") if slot == 0 else ""
	if slot == 3 and tag in [111, 109, 107]:
		return "sm_fwd" if tag == 111 else "sm_up" if tag == 109 else "sm_down"
	if slot == 3 and tag in [117, 115, 113]:
		return "fin_fwd" if tag == 117 else "fin_up" if tag == 115 else "fin_down"
	if slot < 2:
		return "dash" if slot == 0 and (bits & 255) == 121 else ""
	match bits & 255:
		129:
			return "up"
		127:
			return "down"
		125:
			return "left"
		123:
			return "right"
	return ""


func confirmed_branch(event: Dictionary) -> String:
	if _branch_seq > 0 and _branch_seq == event.get("castSeq") and _branch_skill == event.get("skill"):
		_branch_seq = 0
		return _branch
	return ""


func _event(event: Dictionary) -> void:
	var kind := _number(event.get("kind"), Event.DEATH)
	var id := _number(event.get("id"), ACTORS + BOLTS - 1)
	if id < 0:
		return
	if kind == Event.EFFECT_START or kind == Event.EFFECT_END:
		# 在飞重建可能早于施法者进入本席视图。效果只占独立槽，不给目标表增添任何可选对象。
		if id < ACTORS:
			return
		_effects[id - ACTORS] = 1 if kind == Event.EFFECT_START else 0
		notice.emit(event)
		return
	if kind < Event.CAST or not known(id) or _number(event.get("incarnation"), SAFE_INT) != _birth[id]:
		return
	if kind == Event.HIT and event.get("source") == id:
		var skill := _number(event.get("skill"))
		if skill >= ATTACK_FIST and skill < AWAKEN and (_number(event.get("hitIndex"), 65535) & 1) != 0:
			var branch := melee_branch(event)
			if branch == "":
				return
			if id == self_id:
				_branch_seq = _number(event.get("castSeq"))
				_branch_skill = skill
				_branch = branch
				return
	if kind == Event.CAST and id == self_id:
		var seq := _number(event.get("castSeq"))
		_swing_seqs.erase(seq)
		if pursuit_seq == seq:
			_end_pursuit()
	if kind == Event.CAST and id == self_id and phase == Phase.SENT \
			and _number(event.get("castSeq")) == cast_seq and _answers(_skill, _number(event.get("skill"))):
		var started := _number(event.get("tick"))
		if event.get("ok") != true or started < 0:
			_finish("cast-rejected")
		elif _held_sample > 0 and (_number(event.get("skill")) in HOLDS or _skill in [ATTACK_FIST, ATTACK_SWORD]):
			# 按住时长可能大于等待回执的超时，不能在玩家仍按住时丢掉起手号。之后报朝向用房间实际放的那一招。
			_skill = _number(event.get("skill"))
			_resume()
		else:
			_finish("cast-confirmed")
	elif kind == Event.DEATH:
		if id == self_id:
			_life_tick = maxi(_life_tick, _latest)
		_dead[id] = 1
		if id == self_id or id == pursuit_id:
			_end_pursuit()
		if id == self_id:
			# 本人死亡先于慢频状态时也要停喷。
			_clear_ride()
			_clear_charge()
			_swing_seqs.clear()
			_finish("dead")
	# 仅向表现层通知已核对的原件，绝不修改玩家气血、掉落或修为。
	notice.emit(event)

func frame(header: Dictionary, positions: PackedFloat32Array) -> bool:
	if round_id == 0 or _number(header.get("recoveryId")) != round_id:
		return false
	var tick := _number(header.get("tick"))
	if tick <= _last_frame or tick < _latest:
		return false
	_last_frame = tick
	# 软拥塞帧只有可靠事件，不推进显示步。首见和死亡同帧时，先核对坐标附带的代次。
	if header.get("state") == true:
		if not _rows(header, positions):
			clear()
			return false
		_latest = tick
	var sent: Variant = header.get("sentCombat")
	if sent is Dictionary:
		_sent(sent, tick)
	var events: Variant = header.get("events")
	if events is Array:
		# 服务端同帧先写移除再写击杀。先按旧生命消费回执，再移除旧引用，不能把死亡施加给下一代。
		for event: Dictionary in events:
			_event(event)
		for event: Dictionary in events:
			if _number(event.get("kind")) != Event.REMOVE:
				continue
			var id := _number(event.get("id"), ACTORS - 1)
			if id < 0:
				continue
			_birth[id] = 0
			_dead[id] = 0
			if id == self_id:
				_raid_confirmed = false
				_clear_ride()
				_finish("removed")
	# 服务端可能直接忽略过期或无权限的意图。迟到结果仍可供表现层使用，但不能复活旧待发操作。
	if phase != Phase.IDLE and _waiting_since >= 0 and tick - _waiting_since > 32:
		_finish("expired")
	return true


func _stage(transport: RefCounted, intent: Dictionary, next: Phase) -> bool:
	# 一旦其它意图抢先取样，本次首按即作废，避免旧键迟到。
	_focus_key = 0
	_out = _skill if next == Phase.STAGING else 0
	# 桥接成功只表示暂存。序号以后续 sentCombat 为准，失败不在下一帧重报。
	if _sample >= U32 or transport == null:
		_finish("unavailable")
		return false
	_sample += 1
	phase = next
	_waiting_since = render_tick
	if next == Phase.STAGING:
		_hold_render = render_tick
		_hold_ms = 0
		_hold_at = Time.get_ticks_msec()
	if not transport.call("stage_combat", round_id, _sample, intent):
		_finish("busy")
		return false
	return true


func transform(transport: RefCounted, bound: String, direction: Vector3) -> bool:
	# 人形化龙也能单按果键。传承未装配、尚未收到本轮能力或已变身时不能独立请求。
	if not has_transform or active_inherit != "" or inherit_skill(bound, 0, false, 0) == 0:
		return false
	return _begin_cast(transport, TRANSFORM, direction, false)


# 形态只取本人已确认的本命和解锁数。觉醒不足的槽仍是常态，等级和可用性由房间最终判定。
static func inherit_skill(id: String, slot: int, awake: bool, unlocked: int, riding := false) -> int:
	# 召龙使用本席的私有实体。还没有驭龙状态回执时只允许人形四槽，旧 H 保留独立入口。
	if slot < 0 or slot >= 4 or unlocked < 0 or unlocked > 4 or id == "hualong" and awake and not riding:
		return 0
	var index := INHERITS.find(id)
	if index < 0:
		return 0
	return GATE + 1 + index * 8 + slot + (4 if awake and slot < unlocked else 0)


static func inherit_button(skill: int) -> bool:
	# 没有同轮已成龙的本人凭据，常规入口不能报驭龙编号。
	return skill > GATE and skill < SWORD and not (skill >= DRAGON_E + 4 and skill < DRAGON_E + 8)


func cast(transport: RefCounted, skill: int, direction: Vector3) -> bool:
	if skill not in TAPS and (not inherit_button(skill) and not (ride == "ready" and skill > DRAGON_E + 4 and skill < DRAGON_E + 8) or skill in HOLDS):
		return false
	return _begin_cast(transport, skill, direction, false)


# 换普攻仍报当前兵器的第一段，不能把传承号当段号，也不能用下一次起手充当本次松手。
func hold_attack(transport: RefCounted, id: String, skill: int, direction: Vector3) -> int:
	# 成龙后同一个攻键有长按龙息，旧人形仍走原兵器的短按。
	if id != active_inherit or (id not in ["leishen_zeus", "lihuo_hulu"] and not (id == "hualong" and ride == "ready")) or skill not in [ATTACK_FIST, ATTACK_SWORD]:
		return 0
	if not _begin_cast(transport, skill, direction, true):
		return 0
	return _held_sample


# 追身不接受目标号。由服务端核实同一次击飞后，仍走已有追身位移回执。
func melee_flash(transport: RefCounted, direction: Vector3, rift := false) -> bool:
	flash_seq = 0
	# 传承中闪键先问房间：出窍回神、扎根拔根都不花闪现。房间没认就放开控制，由本机照常闪。
	if active_inherit not in ["", "hualong"] and (kit_drive or rift) and ride == "" and phase == Phase.IDLE:
		return _begin_cast(transport, M1_FLASH, direction, false, true)
	if not flash_ready or not has_melee_hold or active_inherit != "" or ride != "" or phase != Phase.IDLE:
		return false
	# 服务端提示可能在本地绘制之前到达。只给本轮主动闪键一次短等待，不提交尚未显示的时刻。
	if not _begin_cast(transport, M1_FLASH, direction, false, true):
		return false
	flash_ready = false
	return true


func melee_press(transport: RefCounted, skill: int, direction: Vector3, stick: String) -> int:
	if not has_melee_hold or active_inherit != "" or ride != "" or skill not in [ATTACK_FIST, ATTACK_SWORD]:
		return 0
	var index := M1_DIRS.find(stick)
	if index < 0 or not _begin_cast(transport, M1_HOLD + (5 if skill == ATTACK_SWORD else 0) + index, direction, true):
		return 0
	_m1_change = index if index < 3 else 0
	_m1_sent = _m1_change
	return _held_sample


func melee_direction(sample: int, stick: String) -> void:
	if sample > 0 and _held_sample == sample and not _released and _skill >= M1_HOLD and _skill < M1_CHANGE:
		_m1_change = 1 if stick == "up" else 2 if stick == "down" else 0


# 握键期间不进入旧的吐息接拳发送位，避免切断另一个按住动作。
func attack(transport: RefCounted, skill: int, direction: Vector3, stick := "") -> bool:
	if phase == Phase.HELD and _skill >= M1_HOLD and _skill < M1_CHANGE:
		return false
	if skill not in [ATTACK_FIST, ATTACK_SWORD]:
		return false
	# 与聚气同版且本轮收到过能力才使用新上行。传承替换攻键、旧服仍只发原第一段。
	if focus != "" and active_inherit == "":
		if stick in ["up", "down"]:
			skill = (FIST_UP if skill == ATTACK_FIST else SWORD_UP) + (1 if stick == "down" else 0)
		elif stick in ["left", "right"]:
			skill = (FIST_LEFT if skill == ATTACK_FIST else SWORD_LEFT) + (1 if stick == "right" else 0)
	if phase != Phase.HELD:
		return _begin_cast(transport, skill, direction, false)
	if not _ready or transport == null or _released or render_tick < 0 or render_tick != _latest \
			or not direction.is_finite() or direction.is_zero_approx() or _sample >= U32 \
			or not transport.call("stage_combat", round_id, _sample + 1, _cast_intent(skill, direction, render_tick)):
		return false
	_out = skill
	_sample += 1
	phase = Phase.AIMING
	_waiting_since = render_tick
	return true


# 朝向是唯一的战斗输入。坐标、目标和命中都由房间取，这里不带目标编号。
func _cast_intent(skill: int, direction: Vector3, tick: int) -> Dictionary:
	_out_dir = direction.normalized()
	var d := direction.normalized()
	return {"kind": "cast", "skill": skill, "dx": d.x, "dy": d.y, "dz": d.z, "renderTick": tick}


# 对拼只允许独立首段，绝不走吐息接拳、握键或空中追身的发送位。
func grip_press(transport: RefCounted, skill: int, direction: Vector3) -> bool:
	if grip_start < 0 or render_tick < grip_start or ride != "" or _held_sample != 0:
		return false
	if skill == GUARD_KEY and burst_ready or skill in [ATTACK_FIST, ATTACK_SWORD] and grip_taps >= 0:
		return _begin_cast(transport, skill, direction, false, true)
	return false


# 拳剑松开后仍能控制甩向，方向样本不占用新出招号，也不发送目标或速度。
func grip_displayed(transport: RefCounted, direction: Vector3, down: bool) -> void:
	if not _ready or not known(self_id) or grip_start < 0 or ride != "" or _held_sample != 0:
		cancel()
		return
	if phase == Phase.WAIT_DISPLAY:
		if _skill == GUARD_KEY and burst_ready or _skill in [ATTACK_FIST, ATTACK_SWORD] and grip_taps >= 0:
			displayed(transport)
		else:
			cancel()
		return
	render_tick = _latest
	if toss_phase not in [0, 1] or phase != Phase.IDLE or _steer_pending > 0 or render_tick < grip_start or render_tick - _steer_tick < 2:
		return
	if transport == null or _wait_display(transport) or _sample >= U32 or not direction.is_finite() or direction.is_zero_approx():
		return
	var key := M1_CHANGE + (2 if down else 0)
	if transport.call("stage_combat", round_id, _sample + 1, _cast_intent(key, direction, render_tick)):
		_sample += 1
		_steer_pending = _sample
		_steer_tick = render_tick


# 对拼仍然只允许原攻键，不能借擒拿输入发御。
func brawl_press(transport: RefCounted, skill: int, direction: Vector3) -> bool:
	if skill not in [ATTACK_FIST, ATTACK_SWORD] or ride != "" or _held_sample != 0:
		return false
	return _begin_cast(transport, skill, direction, false, true)


func brawl_displayed(transport: RefCounted) -> void:
	if not _ready or not known(self_id) or ride != "" or _held_sample != 0:
		cancel()
		return
	if phase == Phase.WAIT_DISPLAY:
		if _skill in [ATTACK_FIST, ATTACK_SWORD]:
			displayed(transport)
		else:
			cancel()
		return
	render_tick = _latest


# 持续与单次起手都要取同一个显示步和同一代本人，避免不同按法绕过时刻检查。
func _begin_cast(transport: RefCounted, skill: int, direction: Vector3, held: bool, reactive := false) -> bool:
	# 房间会把早按的技能留一小会儿，这期间回执还没来。换一颗键再按就以新的为准，和单机的缓冲一样只记最后一下。
	var waiting := phase == Phase.SENT and _held_sample == 0
	var delayed := reactive and render_tick >= 0 and render_tick < _latest and _latest - render_tick <= 2 and _sample < U32
	if not _ready or (phase != Phase.IDLE and not waiting) or render_tick < 0 or (render_tick != _latest and not delayed) or not known(self_id):
		return false
	if not direction.is_finite() or direction.is_zero_approx():
		return false
	_skill = skill
	_held_sample = _sample + 1 if held else 0
	cast_seq = 0
	result = ""
	# 150 毫秒往返时，侧车上一轮刚发完包，直接暂存可能再错过一个世界步。
	# 只有桌面异步桥需要延后首次取样。网页同步桥和已送出的输入完全不改时。
	if _sample < U32 and (delayed or _wait_display(transport) or _steer_pending > 0):
		_focus_key = 0
		_press_dir = direction
		_waiting_since = render_tick
		_press_deadline = Time.get_ticks_msec() + 100
		phase = Phase.WAIT_DISPLAY
		return true
	return _stage(transport, _cast_intent(skill, direction, render_tick), Phase.STAGING)


func _wait_display(transport: RefCounted) -> bool:
	return transport != null and transport.has_method("wait_for_combat_frame") and transport.call("wait_for_combat_frame") == true


# 只缓冲显示落后或转空首个移动样本还在等待。握手未完成、桥拒绝、已有起手和换轮都不能靠重试绕过。
func focus_press(transport: RefCounted, skill: int, direction: Vector3, window: float, entering_air := false) -> int:
	if skill not in [GATHER_KEY, GUARD_KEY] or _focus_key != 0:
		return 0
	if render_tick == _latest and not entering_air:
		return hold(transport, skill, direction)
	if not _ready or not known(self_id) or render_tick < 0 or phase != Phase.IDLE or focus != "idle" or active_inherit == "hualong":
		return 0
	_focus_key = skill
	_focus_birth = _birth[self_id]
	_focus_form = active_inherit
	_focus_left = window
	return FOCUS_PENDING


func focus_resume(transport: RefCounted, direction: Vector3, dt: float, pressed: bool, entering_air := false) -> int:
	var key := _focus_key
	_focus_key = 0
	_focus_left -= dt
	if key == 0 or not pressed or _focus_left <= 0.0 or not _ready or not known(self_id) or _birth[self_id] != _focus_birth \
			or phase != Phase.IDLE or focus != "idle" or active_inherit != _focus_form:
		return 0
	return focus_press(transport, key, direction, _focus_left, entering_air)


# 返回本轮输入采样号供配对，不能让迟到的抬键释放同一按键的下一次施放。
func hold(transport: RefCounted, skill: int, direction: Vector3) -> int:
	# 只在已收到新服本人状态的房间开放。化龙仍走原有 H 和人形技能。
	if skill in [GATHER_KEY, GUARD_KEY]:
		if focus != "idle" or active_inherit == "hualong":
			return 0
	elif skill not in HOLDS or skill == DRAGON_E + 4 and ride != "ready":
		return 0
	if not _begin_cast(transport, skill, direction, true):
		return 0
	return _held_sample


# 按住期间刷新瞄准：再发一份同技能的起手报文，房间认出持续动作后只改朝向，不算新招也没有回执。
# 桥忙时直接跳过这一次，不能像起手那样把整段按住作废。
func sample_aim(transport: RefCounted, sample: int, direction: Vector3) -> void:
	# 按键和镜头更新先于本帧显示确认。异步桥只在同一招仍按住时取最新朝向。
	if transport != null and transport.has_method("wait_for_combat_frame"):
		if phase == Phase.HELD and not _released and sample > 0 and sample == _held_sample:
			_aim_dir = direction
			_aim_deadline = Time.get_ticks_msec() + 100
		return
	aim(transport, sample, direction)


func aim(transport: RefCounted, sample: int, direction: Vector3) -> bool:
	if not _ready or transport == null or sample <= 0 or sample != _held_sample or _released or phase != Phase.HELD \
			or _skill not in [HEAT, RAY, BREATH, QI, QI_AWAKE] or render_tick < 0 or render_tick != _latest \
			or not direction.is_finite() or direction.is_zero_approx() or _sample >= U32:
		return false
	if not transport.call("stage_combat", round_id, _sample + 1, _cast_intent(_skill, direction, render_tick)):
		return false
	_out = 0
	_sample += 1
	phase = Phase.AIMING
	_waiting_since = render_tick
	return true


func _hold_time() -> void:
	var now := Time.get_ticks_msec()
	_hold_ms += mini(now - _hold_at, 100)
	_hold_at = now


func release_hold(rid: int, sample: int) -> bool:
	# 还没取样就松手，不产生无主的释放包。
	if sample == FOCUS_PENDING and rid == round_id and _focus_key != 0:
		_focus_key = 0
		return true
	if rid != round_id or sample <= 0 or sample != _held_sample or _released or not _ready:
		return false
	# 护体和聚气在采样前松开不能产生新动作，普通点按的最短施放仍交由服务器处理。
	if phase == Phase.WAIT_DISPLAY and _skill in [GUARD_KEY, GATHER_KEY]:
		_finish("cancelled")
		return true
	_released = true
	_hold_time()
	return true


# 必须在 displayed 之后取当步真实按键。松手、待发技能和基线恢复均优先，空闲采样最多十赫兹。
var _steer_code := 0

func steer(transport: RefCounted, stick: Vector2, vertical: int, sprint: bool, facing: Vector3) -> bool:
	var kit := active_inherit not in ["", "hualong"] and ride == ""
	if not kit and (ride != "ready" or active_inherit != "hualong") or not _ready or not known(self_id) or _released or transport == null \
			or phase not in [Phase.IDLE, Phase.HELD] or _steer_pending > 0 or _sample >= U32 or _wait_display(transport) \
			or render_tick < 0 or render_tick != _latest or render_tick <= _steer_tick or not stick.is_finite() \
			or absi(vertical) > 1 or not facing.is_finite() or facing.is_zero_approx():
		return false
	var size := stick.length()
	var sector := (posmod(roundi(atan2(stick.x, -stick.y) * 4.0 / PI), 8) + 1) if size > 0.08 else 0
	var code := RIDE_KEY + sector + (9 if sprint and size > 0.2 else 0) + (vertical + 1) * 18
	var idle := sector == 0 and vertical == 0
	if kit and idle and _steer_idle:
		return true
	# 按着不变时最多每秒十次，传承换方向、起跳和松手当步就报，少等一拍。
	if render_tick - _steer_tick < 2 and (not kit or code == _steer_code):
		return false
	if not transport.call("stage_combat", round_id, _sample + 1, _cast_intent(code, facing, render_tick)):
		return false
	_sample += 1
	_steer_tick = render_tick
	_steer_pending = _sample
	_steer_idle = idle
	_steer_code = code
	return true


# 御风突进只低频上报镜头朝向，普通空战快档不会自行获得高速许可，也不抢首按与抬键。
func wind_view(transport: RefCounted, facing: Vector3) -> bool:
	if not has_melee_hold or not _ready or active_inherit != "" or ride != "" or charging != 0 or phase != Phase.IDLE \
			or _steer_pending > 0 or _sample >= U32 or render_tick < 0 or render_tick != _latest or render_tick - _steer_tick < 3 \
			or not facing.is_finite() or facing.is_zero_approx() or transport == null or _wait_display(transport):
		return false
	if not transport.call("stage_combat", round_id, _sample + 1, _cast_intent(M1_WIND, facing, render_tick)):
		return false
	_steer_pending = _sample + 1
	_sample += 1
	_steer_tick = render_tick
	return true


func displayed(transport: RefCounted, allow_press := true) -> void:
	if not _ready or not known(self_id):
		return
	render_tick = _latest
	if not _released:
		_hold_time()
	if phase == Phase.WAIT_DISPLAY:
		# 失焦、换代或长帧后不得补出旧招。侧车拒绝也只处理一次，不重试。
		if not allow_press or Time.get_ticks_msec() >= _press_deadline or render_tick - _waiting_since > 2:
			_finish("cancelled")
		elif _steer_pending == 0 and render_tick > _waiting_since and not _wait_display(transport):
			var direction := _press_dir
			_press_dir = Vector3.ZERO
			_press_deadline = 0
			_stage(transport, _cast_intent(_skill, direction, render_tick), Phase.STAGING)
		return
	if _aim_deadline != 0:
		if not allow_press or _released or phase != Phase.HELD or Time.get_ticks_msec() >= _aim_deadline:
			_aim_deadline = 0
		elif not _wait_display(transport):
			_aim_deadline = 0
			aim(transport, _held_sample, _aim_dir)
	# 只在方向改变时附加一条无目标按键，复用方向发送位。抬手始终引用最初的发送号。
	if phase == Phase.HELD and _skill >= M1_HOLD and _skill < M1_CHANGE and _m1_sent != _m1_change \
			and allow_press and _steer_pending == 0 and _sample < U32 and not _wait_display(transport):
		if transport.call("stage_combat", round_id, _sample + 1, _cast_intent(M1_CHANGE + _m1_change, Vector3.FORWARD, render_tick)):
			_sample += 1
			_steer_pending = _sample
			_m1_sent = _m1_change
	# 正常抬键同样避免错过侧车合包。失焦后可能不再收到显示回调，已有的松手立即送出。
	if _steer_pending > 0 or allow_press and (_released or _orphan_focus > 0) and _wait_display(transport):
		return
	if phase == Phase.IDLE and _orphan_focus > 0:
		var seq := _orphan_focus
		_orphan_focus = 0
		_stage(transport, {"kind": "release", "castSeq": seq, "renderTick": render_tick}, Phase.RELEASING)
		return
	# 同帧松手也要等真实发送号，避免侧车往返导致额外等待一次服务器起手确认。
	if _released and cast_seq > 0 and phase in [Phase.SENT, Phase.HELD]:
		# 画面卡住时松手会压后好几步。短按报真正抬键那一步，免得被当成蓄重；长按仍报当前步。
		var at := render_tick
		if _skill >= M1_HOLD and _skill < M1_CHANGE and _hold_ms < 240 and render_tick - _hold_render >= 5:
			at = mini(at, _hold_render + _hold_ms / 50)
		_stage(transport, {"kind": "release", "castSeq": cast_seq, "renderTick": at}, Phase.RELEASING)
