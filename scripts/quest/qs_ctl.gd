extends Node
## NQ-01 新手任务 · 总控（设计 _tasks/newbie/DESIGN.md）。没毕业的号由 qs_boot.gd 建一个，挂在它下面，跟到毕业 / 跳过为止。
##   · 新号开机直接落在涩谷大鸟居外（boot_city / pick_spawn），边跑图边接任务；
##   · 一次只有一条任务：说话（qs_say）→ 追踪条（qs_track）→ 第一次用到的动作弹教学卡（qs_card）→ 做完打勾 → 下一条；
##   · 做没做到由 qs_watch 看，地点由 qs_anchor 换成坐标，进度存 qs_store。文案、次数、顺序全在 qs_defs。
## 只管提示，不发奖励、不改收益；打怪、搜索、撤离、穿装备都走原来的结算。联机房间（账号档在服务端）先不开。
## 自检：_tasks/newbie/flow_test.gd。故意不写 class_name：用 load 引用。

const QD := preload("res://scripts/quest/qs_defs.gd")
const QStore := preload("res://scripts/quest/qs_store.gd")
const Anchor := preload("res://scripts/quest/qs_anchor.gd")
const Watch := preload("res://scripts/quest/qs_watch.gd")
const Track := preload("res://scripts/quest/qs_track.gd")
const QsCard := preload("res://scripts/quest/qs_card.gd")
const Say := preload("res://scripts/quest/qs_say.gd")
const Menu := preload("res://scripts/quest/qs_menu.gd")
const Npc := preload("res://scripts/quest/qs_npc.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Mob := preload("res://scripts/raid_mob.gd")
const Inh := preload("res://scripts/inherit/inherit_store.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const Sfx := preload("res://scripts/sfx.gd")
const BossEvent := preload("res://scripts/boss_kit/bk_event.gd")
const Marks := preload("res://scripts/worldmap/map_markers.gd")      # 小地图 / 世界地图上的任务标记

## 任务里教过的，就不用 unlock_ui.gd 那套「第一次用」的提示再教一遍：任务 id → unlocks.gd 的条目
const TAUGHT := {"1-4": "dash", "1-5": "skill1", "2-6": "shenshi", "3-6": "inherit"}
const LIFE := ["bag", "scan", "ride"]      # 学一次就会的：接任务前就做过，接到时直接过
const CARD_GAP := 20.0                     # 两张教学卡至少隔这么久
const CARD_LAG := 2.4                      # 接到任务多久后弹卡（先看完那句话）
const FIGHT_R := 15.0
const FIGHT_WAIT := 8.0                    # 一直在打，最多等这么久（弹卡时世界是停的）
const STUCK := 90.0                        # 这么久没进展就再提醒一次
const NPC_ON := 150.0
const NPC_OFF := 200.0
const REACH_NPC := 6.0
const REACH := 14.0
const FACE_R := 12.0
const LEAVE_R := 9.0                       # 当面说话时走出这么远，对话条自己收（开口时就站得远的，再走远 3 米才收）
const BAG_T := 240.0                       # 掉在地上的东西最多惦记这么久
const NPC_YAW := {"rin": 0.0, "komachi": -PI * 0.5, "misaki": 0.0}
## 落点：[地点名, 偏多少, 朝向（镜头 yaw，前方 = (-sin, -cos)）]
const LAND := {"rin": ["land", Vector2.ZERO, 0.0], "komachi": ["komachi", Vector2(-9.0, 0.0), -PI * 0.5], "misaki": ["misaki", Vector2(0.0, 10.0), 0.0]}
const HALL_POS := Vector2(14.0, 80.0)      # 学院里：左上角时辰牌底下

var main: Node
var player: Player
var touch := false
var q := {}                    # 现在这条任务
var cnt := {}                  # 动作 → 做了几次（这条任务开始后）
var phase := ""                # "new" 等着亮出来 / "talk" 当面说着、等接受 / "run" 做着
var place := ""                # "city" / "hall" / "other"
var track: Control = null
var say: CanvasLayer = null
var card: CanvasLayer = null
var menu: CanvasLayer = null
var anchor: RefCounted
var watch: RefCounted
var log_on := false            # 自检：打印每一步

var _lv_id := 0
var _raid: Node = null
var _hall: CanvasLayer = null
var _shown := ""
var _npc := {}
var _t := 0.0
var _slow := 0.0
var _card_id := ""
var _card_t := 0.0
var _gap := 999.0
var _ring_off := false
var _idle := 0.0
var _best := INF               # 离目标最近到过多少米：又近了 10 米就算有进展
var _via := 0
var _got := false              # 任务的目标已经做到（可能还在等怪清完）
var _sweep: Array = []         # 目标做到了、还没清掉的怪；空 = 可以收尾
var _sweep_n := 0
var _mark: Variant = null      # 清怪时指着哪一只：没倒就不换
var _talk_r := LEAVE_R
var _relax := false            # 1-8：石台上的精英打不动 / 找不到，改成打倒 4 只
var _dying := false
var _corpse := Vector3.INF
var _corpse_t := 0.0
var _end := false


func _ready() -> void:
	name = "NewbieQuest"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("newbie_quest")
	player = main.get("player")
	touch = bool(main.get("_touch"))
	log_on = Profile.test_mode()
	anchor = Anchor.new()
	anchor.set("main", main)
	watch = Watch.new()
	watch.call("setup", main)
	watch.connect("did", _on_did)
	say = Say.new()
	say.set("touch", touch)
	add_child(say)
	say.connect("finished", _on_said)
	_hall = CanvasLayer.new()
	_hall.layer = 3
	_hall.visible = false
	add_child(_hall)
	# 1 级开放了什么由任务来教，不弹「1 级开放」那一页
	if Profile.lv() <= 1:
		Unl.ack()
	_begin(QStore.cur())


func _log(s: String) -> void:
	if log_on:
		print("[quest] %.1f 秒 %d 帧 " % [Time.get_ticks_msec() / 1000.0, int(Engine.get_frames_per_second())], s)


## 开机直接落进涩谷：第一章还没打出来（带回去之前）
func boot_city() -> bool:
	return int(q.get("ch", 0)) == 1 and not bool(q.get("hall", false))


## 搜打撤挑好出生点以后来问（rk_glue.gd）：没毕业就落在当前这一段的接头人旁边；倒下再起也在这儿
func pick_spawn(glue: Node) -> void:
	if q.is_empty() or str(main.get("_level_id")) != "city":
		return
	var lv: Node3D = glue.get("level")
	var l: Array = LAND[_land_who()]
	var v: Vector2 = Anchor.AT[l[0]] + (l[1] as Vector2)
	glue.set("spawn", Vector3(v.x, float(lv.call("floor_at", v.x, v.y)) + 0.05, v.y))
	glue.set("spawn_yaw", float(l[2]))


func _land_who() -> String:
	var ch := int(q["ch"])
	if ch == 1 or str(q["id"]) in ["2-1", "2-2", "2-3"]:
		return "rin"
	return "komachi" if ch == 2 or str(q["id"]) == "3-1" else "misaki"


# ====================================================================
# 一条任务的开始和结束
# ====================================================================

func _begin(id: String) -> void:
	q = QD.quest(id)
	cnt.clear()
	phase = "new"
	_shown = "-"
	_card_id = ""
	_card_t = 0.0
	_ring_off = false
	_idle = 0.0
	_best = INF
	_via = 0
	_relax = false
	_got = false
	_sweep = []
	_sweep_n = 0
	_mark = null
	watch.call("fresh")
	if q.is_empty():
		return
	for a: String in LIFE:
		cnt[a] = QStore.life(a)
	var c := str(q["card"])
	if c != "" and not QStore.seen(c):
		_card_id = c
	_log("开始 %s %s" % [id, q["title"]])
	if place == "city":
		_respawn_here()


func _respawn_here() -> void:
	var lv: Variant = main.get("level")
	var glue: Variant = lv.get("_raid_glue") if is_instance_valid(lv) else null
	if is_instance_valid(glue):
		pick_spawn(glue)


func _finish_quest(skipped := false) -> void:
	var id := str(q["id"])
	_log("%s %s" % ["跳过" if skipped else "完成", id])
	QStore.mark_done(id)
	if is_instance_valid(track):
		track.call("complete", {})
	if not skipped:
		Sfx.play("pickup", -8.0, 1.25)
		if TAUGHT.has(id):
			Unl.mark_used(str(TAUGHT[id]))
	var u := QStore.data()
	(u["later"] as Array).erase(id)
	var nid := QD.next_id(id)
	if str(u.get("back", "")) != "" and id == "1-10":
		nid = str(u["back"])
		u["back"] = ""
	if nid == "1-10" and not _can_wear():
		(u["later"] as Array).append(nid)      # 这趟没带回能穿的装备：先往下走，下次带回来再教
		_log("1-10 先放一放：没有能穿的装备")
		nid = QD.next_id(nid)
	QStore.set_cur(nid)
	if nid == "":
		_graduate()
		return
	_begin(nid)


func _graduate() -> void:
	_log("毕业")
	q = {}
	phase = ""
	_end = true
	if is_instance_valid(_raid):
		(_raid.get("hud") as Node).call("banner", "新手毕业", "接下来去哪，你自己定", Color(1.0, 0.86, 0.4))
	get_tree().create_timer(2.0, true, false, true).timeout.connect(queue_free)


func skip_step() -> void:
	if not q.is_empty():
		say.call("close")
		_finish_quest(true)


func skip_all() -> void:
	_log("全部跳过")
	say.call("close")
	QStore.skip_all()
	q = {}
	phase = ""
	_end = true
	if is_instance_valid(track):
		track.call("show_quest", {})
	queue_free()


func _exit_tree() -> void:
	if place == "city" and is_instance_valid(main.get("level")):
		_quiet_boss(false)
	if is_instance_valid(track) and track.get_parent() != _hall:
		track.queue_free()
	for n: Variant in _npc.values():
		if is_instance_valid(n):
			(n as Node).queue_free()


# ====================================================================
# 每一帧
# ====================================================================

func _process(dt: float) -> void:
	if _end or q.is_empty() or not is_instance_valid(player):
		return
	var lv: Variant = main.get("level")
	if bool(main.get("_switching")):
		_hall.visible = false
		say.visible = false
		return
	var pl := _where(lv)
	var id := (lv as Node).get_instance_id() if is_instance_valid(lv) else 0
	if pl != place or id != _lv_id:
		_lv_id = id
		_enter(pl, lv)
	if get_tree().paused:
		return
	watch.call("step", dt, int(Profile.stats().get("out", 0)))
	if q.is_empty() or _end:
		return
	var ok := _ui_ok()
	_hall.visible = ok and place == "hall"
	say.visible = ok
	_gap += dt
	_t += dt
	if _t < 0.1:
		return
	var el := _t      # 帧率很低时一跳不止 0.1 秒，按真过去的时间算
	_t = 0.0
	_step(el, ok)


func _where(lv: Variant) -> String:
	if is_instance_valid(lv):
		return "city" if str(main.get("_level_id")) == "city" and is_instance_valid(lv.get("raid")) else "other"
	var hub: Variant = main.get("hub")
	return "hall" if is_instance_valid(hub) and bool(hub.get("active")) else "other"


## 换了地方：追踪条挂到那边去，任务重新亮一遍
func _enter(pl: String, lv: Variant) -> void:
	place = pl
	_shown = "-"
	_raid = null
	_corpse = Vector3.INF
	_dying = false
	_npc.clear()      # 跟着关卡一起没了
	if is_instance_valid(track):
		track.queue_free()
	track = null
	if phase == "talk":
		phase = "new"
	say.call("close")
	if pl == "other":
		return
	track = Track.new()
	track.set("player", player)
	track.set("touch", touch)
	track.connect("tapped", open_menu)
	if pl == "hall":
		_hall.add_child(track)
		track.call("place", HALL_POS)
		_try_later()
		return
	_raid = (lv as Node).get("raid")
	(_raid.get("hud") as Node).add_child(track)
	anchor.call("on_level", lv, _raid)
	watch.call("on_level", _raid)
	_seat()
	if int(q["ch"]) == 1:
		var n := int(anchor.call("hush", anchor.call("spot", "land"), 32.0, 900.0))
		_log("进涩谷：落点旁 %d 群怪先歇着" % n)


func _seat() -> void:
	if place == "city" and is_instance_valid(track):
		var tl: Vector2 = (_raid.get("hud") as Node).call("_tl_block")
		track.call("place", Vector2(14.0, tl.y + 14.0))


## 回到学院：之前放一放的「穿装备」现在有东西能穿了就先教它，教完接着原来那条
func _try_later() -> void:
	var u := QStore.data()
	var l: Array = u["later"]
	if not l.has("1-10") or str(q["id"]) == "1-10" or not _can_wear():
		return
	if not Profile.gear().is_empty():
		l.erase("1-10")      # 自己已经会穿了
		QStore.mark_done("1-10")
		QStore.save()
		return
	u["back"] = str(q["id"])
	QStore.set_cur("1-10")
	_begin("1-10")


func _can_wear() -> bool:
	if not Profile.gear().is_empty():
		return true
	for it: Dictionary in Profile.stash():
		if str(it.get("kind", "")) == "gear" and not Gear.unid(it) and Gear.ilv(it) <= Profile.lv():
			return true
	return false


## 现在能不能亮任务的东西：不压演出、结算、别的整页界面
func _ui_ok() -> bool:
	if is_instance_valid(card) or is_instance_valid(menu):
		return false
	if place == "city":
		if not is_instance_valid(_raid) or not bool(_raid.get("running")) or bool(_raid.get("_dying")) or player.dead:
			return false
		var cam: Variant = main.get("cam")
		return float(cam.get("cine_k")) < 0.01 and bool((_raid.get("hud") as Node).get("visible"))
	if place == "hall":
		var hud: Variant = main.get("hud")
		var hub: Variant = main.get("hub")
		if not is_instance_valid(hud) or not bool(hud.call("_hall_clear")) or bool(hub.get("meditating")):
			return false
		var unl: Variant = hud.get("_unl")
		return not (is_instance_valid(unl) and bool(unl.call("is_open")))
	return false


func _step(dt: float, ok: bool) -> void:
	_slow -= dt
	var slow := _slow <= 0.0
	if slow:
		_slow = 0.5
	if place == "city":
		_step_city(slow)
	if phase == "new" and ok and is_instance_valid(track) and not bool(track.call("busy")):
		_present()
	if phase == "talk" and _walked_off():
		_log("走开了，对话收起")
		say.call("close")
	if phase != "run":
		return
	# 先撞上怪就先教打架（设计第 2 节第 3 条）
	if str(q["id"]) in ["1-1", "1-2"] and place == "city" and (int(cnt.get("kill", 0)) + int(cnt.get("combo", 0)) > 0 or _fight(12.0)):
		if str(q["id"]) == "1-1":
			QStore.mark_done("1-1")
		QStore.mark_done("1-2")
		_log("提前遇到怪，跳到 1-3")
		say.call("close")
		QStore.set_cur("1-3")
		_begin("1-3")
		return
	if not _got and _met():
		_got = true
	if _got and (_card_id == "" or not bool(q.get("first", false))):
		# 目标做到了，怪还没清完：先不收尾，不然下一条的话和教学卡会冒在架打到一半的时候（负责人 2026-12-23）
		_sweep = _left()
		if _sweep.is_empty() and not (place == "city" and _dying):
			_finish_quest()
			return
		if _sweep.size() != _sweep_n:
			if _sweep_n == 0:
				_log("%s 目标做到了，还有 %d 只没清" % [q["id"], _sweep.size()])
				_best = INF
				_shown = "-"      # 追踪条马上换字，不等半秒一次的刷新
			_sweep_n = _sweep.size()
			_idle = 0.0
	if ok:
		if _sweep.is_empty():
			_step_card(dt)
		_step_view(slow)
		_step_stuck(dt)


func _step_city(slow: bool) -> void:
	# 倒下：记住东西掉在哪
	var dy := bool(_raid.get("_dying"))
	if dy and not _dying:
		_corpse = player.global_position
		_corpse_t = 0.0
		if str(q["id"]) == "1-8":
			_set_relax()
	_dying = dy
	if not slow:
		return
	_seat()
	if is_instance_valid(track):
		track.set("compact", _driving())
	if int(q["ch"]) == 1:
		anchor.call("keep_torii")
	_quiet_boss(int(q["ch"]) == 1)
	if str(q["id"]) == "1-8" and int(cnt.get("elite", 0)) == 0 and not _relax:
		if anchor.call("elite", anchor.call("spot", "shrine"), Anchor.SHRINE_R) == null:
			_set_relax()
		else:
			anchor.call("wake_elite", anchor.call("spot", "shrine"), Anchor.SHRINE_R)
	if str(q["id"]) == "2-7" and int(cnt.get("elite", 0)) == 0:
		anchor.call("wake_elite", anchor.call("spot", "gacha_tower"), Anchor.TOWER_R)
	if _corpse.is_finite() and not dy:
		_corpse_t += 0.5
		if _corpse_t > BAG_T or not _loot_at(_corpse):
			_corpse = Vector3.INF
	# 接头人：近了才建，远了就拆；地图上一直有（那一带探索过才显示）
	for who: String in QD.WHO:
		var at: Vector3 = anchor.call("spot", who)
		if not Marks.has("npc:" + who) and at.is_finite():
			Marks.add("npc:" + who, "npc", at, {"owner": self, "name": str(QD.WHO[who])})
		var d := Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length()
		if not is_instance_valid(_npc.get(who)):
			if d < NPC_ON:
				var n := Npc.new()
				(main.get("level") as Node).add_child(n)
				n.global_position = at
				n.setup(who, str(QD.WHO[who]), player, float(NPC_YAW[who]), bool(main.get("_mobile")))
				_npc[who] = n
		elif d > NPC_OFF:
			(_npc[who] as Node).queue_free()
			_npc.erase(who)


## 第一章没做完：首领降临的大牌子先不出（事件照常走，别人照样能打）。只藏播报那一层，不碰它的计时
func _quiet_boss(on: bool) -> void:
	var cb: Node = (main.get("level") as Node).get_node_or_null("CityBoss")
	if cb == null:
		return
	for n: Node in cb.get_children():
		if n is BossEvent:
			var l: Variant = n.get("_layer")
			if is_instance_valid(l):
				(l as CanvasLayer).visible = not on


func _set_relax() -> void:
	if not _relax:
		_relax = true
		cnt["kill"] = 0
		_shown = "-"
		_log("1-8 改成打倒 4 只")


func _loot_at(p: Vector3) -> bool:
	for pk: Variant in _raid.get("_pickups"):
		if is_instance_valid(pk) and (pk as Node3D).global_position.distance_to(p) < 9.0:
			return true
	return false


## r 米内有没有怪正在追我 / 打我
func _fight(r: float) -> bool:
	if not is_instance_valid(_raid):
		return false
	for m: Variant in _raid.get("_mobs"):
		if is_instance_valid(m) and bool(m.call("is_alive")) and int(m.get("state")) in [Mob.S.CHASE, Mob.S.WIND, Mob.S.STRIKE, Mob.S.RECOVER] \
				and (m as Node3D).global_position.distance_to(player.global_position) < r:
			return true
	return false


## 收尾前还要清掉哪些怪。打怪的任务（clear）：交过手的那几群全倒下；别的任务：追着我的打掉就行。
## 开着车、撤离的不等：人就是要走
func _left() -> Array:
	# 「进到这张图」就算的任务（2-1）不等：一落地就被怪盯上，会卡在这儿换不了下一条
	if place != "city" or _driving() or str(q.get("at", "")) == "city":
		return []
	for a: Array in _acts():
		if str(a[0]) == "extract":
			return []
	return watch.call("left", bool(q.get("clear", false)))


func _driving() -> bool:
	var veh: Variant = main.get("_veh")
	return is_instance_valid(veh) and bool(veh.get("driving"))


func _windup() -> bool:
	if not is_instance_valid(_raid):
		return false
	for m: Variant in _raid.get("_mobs"):
		if is_instance_valid(m) and int(m.get("state")) == Mob.S.WIND and (m as Node3D).global_position.distance_to(player.global_position) < FIGHT_R:
			return true
	return false


# ====================================================================
# 说话 → 追踪条 → 教学卡
# ====================================================================

func _hint() -> String:
	var h: Variant = q.get("hint")
	return str((h as Array)[0 if touch else 1]) if h is Array else ""


func _npc_near(who: String) -> bool:
	if place != "city":
		return false
	var at: Vector3 = anchor.call("spot", who)
	return Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length() < FACE_R


func _present() -> void:
	var who := str(q["who"])
	var nm := str(QD.WHO[who])
	if q.has("hi") and _npc_near(who):
		if not is_instance_valid(_npc.get(who)):
			return      # 人还没建出来（半秒查一次）：等他站好再开口
		_talk(who, [str(q["hi"]), str(q["say"])], _hint())
		return
	phase = "run"
	say.call("open", nm, [str(q["say"])], {"hint": _hint(), "secs": 7.0 if _hint() != "" else 4.5})


## 当面说：说完、点「接受」，或者人走开了，都会收
func _talk(who: String, what: Array, hint := "") -> void:
	phase = "talk"
	_talk_r = maxf(LEAVE_R, (anchor.call("spot", who) as Vector3).distance_to(player.global_position) + 3.0)
	say.call("open", str(QD.WHO[who]), what, {"face": true, "hint": hint})


func _walked_off() -> bool:
	return place == "city" and (anchor.call("spot", str(q["who"])) as Vector3).distance_to(player.global_position) > _talk_r


## 接任务的话没听完就走开 = 接下了（要做什么写在追踪条上）；毕业那段没听完不算，走回来重新说
func _on_said(accepted: bool) -> void:
	if phase == "talk":
		phase = "run"
		if accepted and str(q["kind"]) == "talk":
			cnt["talk"] = 1


func _step_card(dt: float) -> void:
	if _card_id == "" or _corpse.is_finite():      # 正让人回去捡东西：捡完再教
		return
	_card_t += dt
	# 事已经做完、只等看卡（first）：不用再隔 20 秒。talk 类先把话说完再弹
	var only_card := bool(q.get("first", false)) and (int(cnt.get("talk", 0)) > 0 if str(q["kind"]) == "talk" else _todo().is_empty())
	if str(q["kind"]) == "talk" and not only_card:
		return
	if _card_t < CARD_LAG or _gap < CARD_GAP and not only_card or bool(say.call("waiting")):
		return
	if bool(q.get("hall", false)) != (place == "hall"):
		return
	var over := _card_t - maxf(CARD_LAG, 0.0)
	if _card_id == "dodge":
		if not _windup() and (over < 14.0 or not _fight(FIGHT_R)):      # 怪真的抬手了才弹（上一群清完了，要走到下一群跟前）
			return
	elif _fight(FIGHT_R) and over < FIGHT_WAIT:
		return
	_open_card(_card_id)


func _open_card(id: String) -> void:
	_log("教学卡 %s" % id)
	_card_id = ""
	say.call("close")
	card = QsCard.new()
	main.add_child(card)
	card.connect("closed", func(cid: String) -> void:
		QStore.mark_seen(cid)
		_gap = 0.0
		card = null)
	card.call("open", id, {"touch": touch, "touch_ctl": main.get("touch"), "pause_world": _alone()})


## 房间里只有自己：弹卡可以停世界
func _alone() -> bool:
	var net: Variant = main.get("net")
	return not is_instance_valid(net) or not bool(net.get("active")) or (net.get("players") as Dictionary).size() <= 1


## 追踪条现在该写什么：捡东西 > 换地方 > 任务本身
func _view() -> Dictionary:
	if _corpse.is_finite() and place == "city" and not _dying and _loot_at(_corpse):
		return {"id": "_bag", "goal": "回去捡掉在地上的东西", "to": _corpse}
	if not _sweep.is_empty():
		var g0 := "把剩下的怪清掉" if bool(q.get("clear", false)) else "先把追你的怪打掉"
		return {"id": str(q["id"]) + g0, "goal": g0, "to": _sweep_aim()}
	var hall := bool(q.get("hall", false))
	if place == "hall" and (not hall or str(q["at"]) == "city"):
		return {"id": "_gate", "goal": "走进超能传送门", "to": anchor.call("hall_gate")}
	if place == "city" and hall:
		return {"id": "_back", "goal": "先从传送阵回学院", "to": anchor.call("gate", player.global_position)}
	var g := str(q["goal"])
	var a := _todo()
	if not a.is_empty() and QD.ACT_GOAL.has(a[0]):
		g = str(QD.ACT_GOAL[a[0]])
		if str(a[0]) == "pick" and place == "city" and anchor.call("loot", player.global_position) == null:
			g = "再搜一处箱子"      # 箱子里只有会自己吸过来的材料：没东西可捡，别让人干站着
	if str(q["id"]) == "1-8" and _relax:
		g = "变身，打倒 4 只怪" if int(_n("trial")) < 1 and _trial_left() else "打倒 4 只怪"
	var v := {"id": str(q["id"]) + g, "goal": g}
	if place == "city":
		v["to"] = _aim(a)
	return v


func _sweep_aim() -> Variant:
	if is_instance_valid(_mark) and _sweep.has(_mark):
		return _mark
	var bd := INF
	for m: Node3D in _sweep:
		var d := m.global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			_mark = m
	return _mark


func _aim(a: Array) -> Variant:
	if not a.is_empty() and str(a[0]) == "pick":
		var pk: Variant = anchor.call("loot", player.global_position)
		return pk if pk != null else anchor.call("site", player.global_position)
	if str(q["id"]) == "1-8" and _relax:
		return anchor.call("mob", player.global_position)
	if q.has("via"):
		var via: Array = q["via"]
		var p := player.global_position
		var goal: Vector3 = anchor.call("spot", str(q["at"]))
		while _via < via.size():
			var v: Vector3 = anchor.call("spot", str(via[_via]))
			# 到了这个路点，或者已经走到它前头去了（抄近路也不往回指）
			if Vector2(v.x - p.x, v.z - p.z).length() < 60.0 or Vector2(goal.x - p.x, goal.z - p.z).length() < Vector2(goal.x - v.x, goal.z - v.z).length():
				_via += 1
				continue
			return v
		return goal
	return anchor.call("find", str(q["at"]), player.global_position)


## 地图上的任务标记。要去的地方会变（路点、最近的怪），编号不变，正在追踪的不会断
func _map_mark(to: Variant, goal: String) -> void:
	if place != "city" or not (to is Vector3 or is_instance_valid(to)):
		Marks.remove("quest")
		return
	if Marks.has("quest"):
		Marks.update("quest", {"where": to, "name": goal})
	else:
		Marks.add("quest", "quest", to, {"owner": self, "name": goal})


func _step_view(slow: bool) -> void:
	if not is_instance_valid(track) or bool(track.call("busy")):
		return
	var v := _view() if slow or _shown == "-" else {}
	if v.is_empty():
		return
	if str(v["id"]) != _shown:
		_shown = str(v["id"])
		track.call("show_quest", v)
	track.call("set_target", v.get("to"))
	_map_mark(v.get("to"), str(v["goal"]))
	var a := _todo()
	if str(v["id"]).begins_with("_"):
		track.call("set_count", -1, -1)
		track.call("set_note", "")
	elif not _sweep.is_empty():
		track.call("set_note", "还剩 %d 只" % _sweep.size())
	elif str(q["kind"]) == "level":
		track.call("set_note", _lv_note())
	elif not a.is_empty() and int(a[1]) > 1:
		track.call("set_count", int(_n(str(a[0]))), int(a[1]))
	else:
		track.call("set_note", "")
		track.call("set_count", -1, -1)
	# 又近了 10 米算有进展
	var to: Variant = v.get("to")
	if to is Vector3 or is_instance_valid(to):
		var at: Vector3 = to if to is Vector3 else (to as Node3D).global_position
		var d := at.distance_to(player.global_position)
		if d < _best - 10.0:
			_best = d
			_idle = 0.0


func _lv_note() -> String:
	var need := int(q["need"])
	var lv := Profile.lv()
	var left := -float(Profile.data().get("xp", 0.0))
	for l in range(lv, need):
		left += Prog.xp_need(l)
	var per := 0.0
	for m: Variant in _raid.get("_mobs") if is_instance_valid(_raid) else []:
		if is_instance_valid(m) and not bool(m.get("elite")) and not bool(m.get("boss")):
			per = float(_raid.call("kill_exp", int(m.get("lv")), float(m.get("xp_k")), int(m.get("region"))))
			break
	if per <= 0.0:
		return "%d 级 → %d 级" % [lv, need]
	return "%d 级 → %d 级，还差约 %d 只" % [lv, need, maxi(int(ceilf(left / per)), 1)]


func _step_stuck(dt: float) -> void:
	if place != "city" or str(q["kind"]) == "level" and _sweep.is_empty() or _corpse.is_finite():
		_idle = 0.0
		return
	_idle += dt
	if _idle >= STUCK and not bool(say.call("is_open")):
		_idle = 0.0
		say.call("open", str(QD.WHO[str(q["who"])]), [str(_view()["goal"]) + "，不会就问我。"],
				{"hint": "点左上角的任务，可以跳过这一步" if touch else "按 N 可以跳过这一步", "secs": 7.0})


# ====================================================================
# 做没做到
# ====================================================================

func _on_did(act: String) -> void:
	if q.is_empty():
		return
	cnt[act] = int(cnt.get(act, 0)) + 1
	if LIFE.has(act):
		QStore.mark_life(act)
	for a: Array in _acts():
		if str(a[0]) == act:
			_ring_off = true
			_idle = 0.0
			_log("%s %s %d/%d" % [q["id"], act, int(cnt[act]), int(a[1])])


func _trial_left() -> bool:
	return Unl.has("inherit") or Unl.trial_ready(Inh.bound_id())


func _acts() -> Array:
	var out: Array = q.get("acts", [])
	if str(q["id"]) != "1-8":
		return out
	out = []
	if _n("trial") > 0 or _trial_left():      # 试用提前用掉了就不再要求变身
		out.append(["trial", 1])
	out.append(["kill", 4] if _relax else ["elite", 1])
	return out


## 某个动作做了几次。穿装备、抽卡、吃传承看存档里现在的样子，别的看数到几
func _n(act: String) -> int:
	match act:
		"equip":
			return 1 if not Profile.gear().is_empty() else 0
		"draw10":
			return 1 if int(Inh.data().get("draws", 0)) >= 10 else 0
		"bind":
			var id := Inh.bound_id()
			return 1 if id != "" and Unl.has("inherit") and Unl.tier_open(InhDefs.tier_of(id)) else 0
	return int(cnt.get(act, 0))


## 第一件还没做够的 [动作, 次数]；都够了 = []
func _todo() -> Array:
	for a: Array in _acts():
		if _n(str(a[0])) < int(a[1]):
			return a
	return []


func _met() -> bool:
	match str(q["kind"]):
		"reach":
			if str(q["at"]) == "city":
				return place == "city"
			if place != "city" or _dying:
				return false
			return _near_at(str(q["at"]))
		"level":
			return Profile.lv() >= int(q["need"])
		"act":
			return _todo().is_empty()
		"talk":
			if int(cnt.get("talk", 0)) > 0:
				return true
			if place == "city" and not _dying and _ui_ok() and _near_at(str(q["at"])) and _left().is_empty():
				_talk(str(q["who"]), q["bye"])
	return false


func _near_at(at: String) -> bool:
	var v: Vector3 = anchor.call("spot", at)
	var r := REACH_NPC if QD.WHO.has(at) else REACH
	if _driving():
		r = maxf(r, 16.0)
	return Vector2(v.x - player.global_position.x, v.z - player.global_position.z).length() < r


# ====================================================================
# 别处来问
# ====================================================================

## unlock_ui.gd：任务期间圈哪颗按钮由任务说了算；做过一次就不圈了
func tip_on() -> bool:
	return place == "city" and not q.is_empty()


func quest_tip() -> Dictionary:
	var b := str(q.get("btn", ""))
	if b == "" or phase != "run" or _ring_off or is_instance_valid(card):
		return {}
	if str(q["id"]) == "1-2" and player.is_dashing():
		_ring_off = true
	# 对话条开着时只圈按钮不写字：手机上切换键旁边那几个字正好压在对话条上
	return {"btn": b, "tip": "" if bool(say.call("is_open")) else str(q.get("tip", ""))}


func open_menu() -> void:
	if q.is_empty() or is_instance_valid(menu) or is_instance_valid(card) or not _ui_ok():
		return
	menu = Menu.new()
	main.add_child(menu)
	menu.connect("picked", func(what: String) -> void:
		menu = null
		if what == "step":
			skip_step()
		elif what == "all":
			skip_all())
	menu.call("open", str(q["goal"]), main.get("touch"), _alone())


func _unhandled_input(ev: InputEvent) -> void:
	if touch or not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if k.pressed and not k.echo and k.physical_keycode == KEY_N and _ui_ok() and not q.is_empty():
		get_viewport().set_input_as_handled()
		open_menu()
