extends SceneTree
## 只走真实的战斗桥状态机。图鉴里有尚未开放的传承，必须按协议索引。送出按键也不能冒充本人变身成功。

const View := preload("res://scripts/net_v2/sync.gd")


# 只固定触屏可用尺寸，按钮命中、触点路由和松手仍走正式控制器。
class RideTouch:
	extends "res://scripts/touch_controls.gd"

	func _size() -> Vector2:
		return Vector2(1600.0, 900.0)


class Bridge:
	extends RefCounted
	var sample := 0
	var last := {}

	func stage_combat(_round: int, n: int, data: Dictionary) -> bool:
		sample = n
		last = JSON.parse_string(JSON.stringify(data, "", false, true))
		return true


var view := View.new()
var bridge := Bridge.new()
var tick := 10
var checks := 0
var errors := 0


func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(reason)


func open(rid: int) -> void:
	check(view.baseline({"recoveryId": rid, "selfEntityId": 0, "baselineTick": tick, "tickMs": 50,
			"entityCount": 1, "combat": true, "lastReceivedInputSeq": 1,
			"actors": [{"id": 0, "incarnation": 42}]}, PackedFloat32Array([0, 0, 1, 0])), "同代基线")
	view.control("state", {"state": "ready"})
	view.displayed(bridge)


func state(id: String) -> void:
	tick += 1
	view.life_state({"recoveryId": view.round_id, "tick": tick, "hp": 100, "inherit": id})


# 传承带人走时仍能报摇杆、跳和闪。空档不重复占用发送位，退形后立即收回。
func _check_kit() -> void:
	open(11)
	var forced := {"start": tick, "active": true, "air": true, "kit": true, "x": 0, "y": 0, "z": 0}
	tick += 1
	view.life_state({"recoveryId": view.round_id, "tick": tick, "hp": 100, "inherit": "xuanfeng_pogang", "forced": forced, "pace": 0.4})
	view.displayed(bridge)
	check(view.kit_drive and view.ride == "" and view.grip_start < 0 and is_equal_approx(view.pace, 0.4), "传承受控与移速倍率")
	var before := bridge.last.hash()
	check(view.steer(bridge, Vector2.ZERO, 0, false, Vector3.FORWARD) and bridge.last.hash() == before, "摇杆居中不发空包")
	tick += 1
	view.displayed(bridge)
	check(view.steer(bridge, Vector2(0, -1), 1, true, Vector3.FORWARD) and bridge.last.hash() != before \
			and int(bridge.last.skill) == View.RIDE_KEY + 1 + 9 + 36, "前推疾行带跳")
	check(not view.steer(bridge, Vector2(1, 0), 0, false, Vector3.FORWARD), "上一份未确认不叠发")
	tick += 1
	view.life_state({"recoveryId": view.round_id, "tick": tick, "hp": 100, "inherit": "xuanfeng_pogang", "pace": INF})
	check(not view.kit_drive and view.pace == 1.0, "没有受控字段就交还，非法倍率不用")
	tick += 1
	view.life_state({"recoveryId": view.round_id, "tick": tick, "hp": 100, "inherit": "", "forced": forced, "pace": 0.2})
	check(not view.kit_drive and view.pace == 1.0 and not view.steer(bridge, Vector2(0, -1), 0, false, Vector3.FORWARD), "没有变身不认传承受控")


func ack(seq: int, skill := 0, ok := true) -> void:
	tick += 1
	var events := []
	if skill:
		events.append({"id": 0, "incarnation": 42, "kind": View.Event.CAST,
				"skill": skill, "tick": tick, "castSeq": seq, "ok": ok})
	check(view.frame({"tick": tick, "state": true, "recoveryId": view.round_id, "events": events,
			"sentCombat": {"sample": bridge.sample, "inputSeq": seq}}, PackedFloat32Array()), "侧车发送号")
	view.displayed(bridge)


func _initialize() -> void:
	open(7)
	var zeus := "leishen_zeus"
	view.life_state({"recoveryId": 7, "tick": tick, "hp": 100})
	check(not view.transform(bridge, zeus, Vector3.RIGHT) and bridge.sample == 0, "旧服不发未知编号")
	state("")
	# 旧 H 与独立果键都能合法进入，单按果键不能暗中按下龙息。
	check(view.transform(bridge, "hualong", Vector3.RIGHT) and bridge.last.skill == 277, "化龙独立请求")
	# 基线已收 1。重放此号必须保持暂存，随后新号才表示桥确实送出。
	ack(1)
	check(view.phase == View.Phase.STAGING, "旧发送号不能解开化龙请求")
	ack(2)
	check(view.phase == View.Phase.IDLE and view.active_inherit == "", "化龙只等本人状态")
	check(view.transform(bridge, zeus, Vector3.RIGHT) and bridge.last.skill == 277, "独立变身无目标")
	check(not bridge.last.has("target") and not view.cast(bridge, 277, Vector3.RIGHT), "不能绕过果键")
	ack(3)
	check(view.phase == View.Phase.IDLE and view.active_inherit == "", "送出不代表变身成功")
	state(zeus)
	view.life_state({"recoveryId": 7, "tick": tick - 1, "hp": 100, "inherit": ""})
	view.life_state({"recoveryId": 6, "tick": tick + 1, "hp": 100, "inherit": ""})
	check(view.active_inherit == zeus and not view.transform(bridge, zeus, Vector3.RIGHT), "迟到与旧轮不能解除变身")
	check(View.inherit_skill(zeus, 0, true, 1) == 245 and View.inherit_skill(zeus, 1, true, 1) == 242, "按槽觉醒")
	check(View.inherit_skill("hualong", 3, true, 4) == 0 and View.inherit_skill("空", 0, false, 0) == 0, "未开放键拒绝")
	check(View.inherit_skill(zeus, 4, false, 0) == 0 and View.inherit_skill(zeus, -1, false, 0) == 0, "越界按钮")
	var sample := view.hold_attack(bridge, zeus, View.ATTACK_FIST, Vector3.RIGHT)
	check(sample > 0 and view.release_hold(7, sample), "普攻点按先于真实发送号")
	ack(4, View.ATTACK_FIST)
	check(bridge.last.kind == "release" and bridge.last.castSeq == 4, "只释放真实发送号")
	ack(5)
	state("lihuo_hulu")
	sample = view.hold_attack(bridge, "lihuo_hulu", View.ATTACK_SWORD, Vector3.RIGHT)
	ack(6, View.ATTACK_SWORD)
	check(sample > 0 and view.phase == View.Phase.HELD and not view.aim(bridge, sample, Vector3.UP), "离火不冒充拳剑转向")
	state("")
	check(not view.release_hold(7, sample) and view.phase == View.Phase.IDLE, "退场清旧按住")
	var seq := 7
	for index in View.INHERITS.size():
		var id: String = View.INHERITS[index]
		state(id)
		for n in 8:
			var skill := View.inherit_skill(id, n % 4, n >= 4, 4)
			# 召龙与人形其他槽一同验证。未接入的驭龙空位仍须拒绝。
			if id == "hualong" and n >= 4:
				check(skill == 0 and not view.cast(bridge, View.DRAGON_E + n, Vector3.RIGHT), "禁未接入化龙槽")
				continue
			check(skill == 17 + index * 8 + n, "产出顺序 " + id)
			# 对应锁猎、蓄势、普通掌、镜与画星。普通按键和抬键不能混成重复起手。
			if skill in [26, 35, 39, 57, View.DRAGON_E, 113, 117, 137, 141]:
				sample = view.hold(bridge, skill, Vector3.RIGHT)
				check(sample > 0, "按住 " + id)
				ack(seq, skill)
				check(view.phase == View.Phase.HELD and view.release_hold(7, sample), "持续回执 " + id)
				view.displayed(bridge)
				check(bridge.last.kind == "release" and bridge.last.castSeq == seq, "抬键 " + id)
				seq += 1
				ack(seq)
			else:
				check(view.cast(bridge, skill, Vector3.RIGHT), "点按 " + id)
				ack(seq, skill)
			seq += 1
	state(zeus)
	sample = view.hold_attack(bridge, zeus, View.ATTACK_FIST, Vector3.RIGHT)
	ack(seq, View.ATTACK_FIST, false)
	check(not view.release_hold(7, sample), "拒绝后不能抬键")
	open(8)
	check(view.active_inherit == "" and not view.has_transform, "恢复清旧状态")
	check(view.attack(bridge, View.ATTACK_FIST, Vector3.RIGHT), "普通兵器按键保留")
	ack(seq + 1)
	check(view.phase == View.Phase.IDLE, "普通普攻仍按送出腾位")
	# 旧 H 按住和开始变身是同一份请求，新状态抵达不能清掉仍在喷的龙息。
	state("")
	sample = view.hold(bridge, View.DRAGON_E, Vector3.RIGHT)
	ack(seq + 2, View.DRAGON_E)
	state("hualong")
	check(view.phase == View.Phase.HELD and view.release_hold(8, sample), "化龙按住跨本人状态确认")
	view.displayed(bridge)
	check(bridge.last.kind == "release" and bridge.last.castSeq == seq + 2, "化龙按原送出号松手")
	# 只有本轮本人已上座才报方向。侧车尚有转向在途时，技能和松手不能误用该发送号。
	open(9)
	state("hualong")
	check(not view.steer(bridge, Vector2.UP, 1, true, Vector3.FORWARD), "人形不得发送方向")
	check(view.hold(bridge, View.DRAGON_E + 4, Vector3.RIGHT) == 0, "人形不能提前用觉醒槽")
	tick += 1
	var header := {"recoveryId": 9, "tick": tick, "hp": 100, "mp": 12, "inherit": "hualong", "awake": 10.0,
			"forced": {"active": true, "air": true, "start": tick, "x": 0, "y": 20, "z": 0},
			"ride": {"phase": "ready", "yaw": 0.5, "pitch": -0.1}}
	# 先安装同一步的显示帧。两次本人回执都不能擅自推进渲染步，过两步会触发原版首按过期。
	check(view.frame({"tick": tick, "state": true, "recoveryId": 9}, PackedFloat32Array()), "骑乘显示步")
	view.displayed(bridge)
	check(view.raid_state(header) and view.ride == "ready", "同代上座")
	check(view.steer(bridge, Vector2.UP, 1, true, Vector3.RIGHT) and bridge.last.skill == 334, "前进加速上升")
	check(not view.steer(bridge, Vector2.DOWN, -1, false, Vector3.RIGHT), "同帧不挤占桥")
	sample = view.hold(bridge, View.DRAGON_E + 4, Vector3.RIGHT)
	check(sample > 0 and view.phase == View.Phase.WAIT_DISPLAY, "转向在途保留 E")
	ack(2)
	check(view.phase == View.Phase.STAGING and bridge.last.skill == View.DRAGON_E + 4, "新显示步只发送一次 E")
	ack(3, View.DRAGON_E + 4)
	check(view.phase == View.Phase.HELD and view.cast_seq == 3, "只有 E 的发送号能配对")
	check(view.steer(bridge, Vector2.ZERO, -1, false, Vector3.FORWARD) and bridge.last.skill == 288, "喷火中下降")
	check(view.release_hold(9, sample), "先配对松手")
	view.displayed(bridge)
	check(bridge.last.skill == 288, "转向在途不覆盖")
	ack(4)
	check(bridge.last.kind == "release" and bridge.last.castSeq == 3, "优先送原号松手")
	ack(5)
	# 同一个 J 在上座后可按住，不能借用 E 的施放号、复用转向号或被待发松手覆盖。
	sample = view.hold_attack(bridge, "hualong", View.ATTACK_FIST, Vector3.RIGHT)
	check(sample > 0, "上座按攻")
	ack(6, View.ATTACK_FIST)
	check(view.phase == View.Phase.HELD and view.cast_seq == 6, "攻键等抬起")
	check(view.release_hold(9, sample), "攻键按原样本松手")
	view.displayed(bridge)
	check(bridge.last.kind == "release" and bridge.last.castSeq == 6, "攻键松手不误配 E")
	ack(7)
	# 旧包无表现字段也能操控。本次上座的短轨道不应在乱序、断流或恢复后继续生效。
	header.tick = tick
	header.ride.flame = {"kind": "m1", "tick": tick, "yaw": 0.0, "pitch": 0.1}
	header.ride.strike = {"kind": "orb", "tick": tick - 3, "yaw": 0.5, "pitch": -0.2, "reach": 30}
	check(view.raid_state(header) and view.ride_strike.get("kind") == "orb" and view.ride_flame.get("kind") == "m1", "本人短轨道")
	header.ride.flame.yaw = NAN
	check(not view.raid_state(header) and view.ride_flame.yaw == 0.0, "重复回执不能改方向")
	tick += 1
	header.tick = tick
	check(view.raid_state(header) and view.ride_strike.is_empty() and view.ride_flame.is_empty() and view.ride == "ready", "旧攻击和非法火流独立丢弃")
	header.ride.flame.yaw = 0.0
	header.ride.flame.tick = int(header.forced.start) - 1
	header.ride.strike.tick = tick
	header.ride.strike.reach = 76
	tick += 1
	header.tick = tick
	check(view.raid_state(header) and view.ride_strike.is_empty() and view.ride_flame.is_empty(), "旧座和越界距离无效")
	header.ride.strike.reach = 75
	header.ride.flame.tick = tick
	tick += 1
	header.tick = tick
	check(view.raid_state(header) and not view.ride_strike.is_empty() and not view.ride_flame.is_empty(), "下一次正常取样")
	var pad := RideTouch.new()
	pad.room_navigation = true
	pad.room_combat = true
	pad.room_riding = true
	for b: Dictionary in pad.BUTTONS:
		if b.id in ["move", "guard", "dash"]:
			pad._touch_down(pad.BUTTONS.find(b), pad._btn_pos(b))
	check(pad.ride_held("ride_up") and pad.ride_held("ride_down") and pad.ride_held("ride_dash"), "三指升降疾游")
	pad._touch_up(1)
	check(not pad.ride_held("ride_down") and pad.ride_held("ride_up"), "松开降不影响升")
	pad.room_riding = false
	pad.room_riding = true
	check(not pad.ride_held("ride_up") and not pad.ride_held("ride_dash"), "重新上座不继承触点")
	pad.free()
	open(10)
	check(not view.raid_state(header) and view.ride == "" and view.ride_strike.is_empty() and view.ride_flame.is_empty(), "恢复后旧轮无效")
	_check_kit()
	print("传承输入检查 ", checks - errors, "/", checks)
	quit(1 if errors else 0)
