extends Node
## 只驱动正式主场景的入口，账号、玩家、地图和网络均由主脚本接管。

const Clock := preload("res://scripts/combat.gd")
const Profile := preload("res://scripts/raid_profile.gd")
# 只在隔离工程读正式档案门面，避免把页面预览或旧本地档当成服务端回显。
const InheritStore := preload("res://scripts/inherit/inherit_store.gd")
# 花钱的操作走正式的备战页和它的交易服务，选择、确认、回执和重绘都是正式的那套。
const Loadout := preload("res://scripts/loadout/lo_page.gd")
const Own := preload("res://scripts/vehicle/vh_own.gd")
const RELIC := "liuxia_fuxianling"

# 同帧可能连收两次状态，逐个取证，免得只采到重连后的最终画面。
var _watched: Node
var _seen_block := false
var _seen_sync := false
var _leaked_input := false


func _watch_recovery(kind: String, header: Dictionary, _positions: PackedFloat32Array) -> void:
	# 主场景先消费同一条消息，再观察玩家实际控制门与位置，不能只检查报文里的坐标。
	if kind == "game:raid-state" and header.get("forced") is Dictionary:
		var avatar := _main.get("player") as Player
		var point := avatar.global_position
		var force: Dictionary = header.forced
		_report({"event": "forced", "round": header.recoveryId, "start": force.start, "step": header.tick,
			"active": force.active, "controlled": avatar.room_forced, "air": force.air,
			"pos": [point.x, point.y, point.z], "goal": [force.x, force.y, force.z]})
	if kind != "state":
		return
	var state := str(header.get("state"))
	var auth: Node = _main.get("_room_auth")
	var masked: bool = bool(auth.call("blocking")) and auth.get("_shade").is_visible_in_tree()
	if state == "reconnecting":
		_seen_block = masked and auth.get("_message").text == "网络连接中断，正在重新连接…"
		_seen_sync = false
	elif state == "synchronizing" and _seen_block:
		_seen_sync = masked and auth.get("_message").text == "正在恢复游戏…"
	if masked and _main.get("_room_navigation"):
		_leaked_input = true


var _profile_round := -1
var _profile_check := {}
var _main: Node
var _page: JavaScriptObject
var _mailbox := ""
var _last := ""
var _ended := false
# 只在指定路线驱动移动；默认涩谷进退图样本仍让乙号留在大厅。
var _shibuya := OS.get_cmdline_user_args().has("--pf37-shibuya")
# 独立区分旧金山，不能让测试误入同样使用免费阵的东京。
var _sf := OS.get_cmdline_user_args().has("--pf37-sfgate")
var _tower := OS.get_cmdline_user_args().has("--pf37-tokyo")
var _nyc := OS.get_cmdline_user_args().has("--pf37-nyc")
var _target := "sfgate" if _sf else "nyc" if _nyc else ("tokyo_tower" if _tower else "city")
var _observed := Vector3.INF
var _watch_peer := false
# 留出新轮开挡前后的两秒，定位恢复时是角色、桥板还是碰撞先就绪。不写正式状态。
var _gap_watch := -1
var _gap_last := -1
var _moved := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface("XiuxianMainProbe")
		if _page == null:
			set_process(false)
		elif _page.sfgate == true:
			_sf = true
			_target = "sfgate"
		elif _page.nyc == true:
			_nyc = true
			_target = "nyc"
		elif _page.tower == true:
			# Web 没有原生测试参数，隔离桥选择和桌面相同的原图与输入序列。
			_tower = true
			_target = "tokyo_tower"
		elif _page.shibuya == true:
			_shibuya = true
	else:
		_mailbox = OS.get_environment("XIUXIAN_PF42_COMMAND")


# 2026-12-29 起占背包的掉落要按 T 才捡。探针见拾取卡就按，走真实按键和卡片，老路线「站过去就到手」的前提不变。
var _loot_at := 0

func _press_loot() -> void:
	var level: Variant = _main.get("level")
	var view: Variant = level.get("_raid_view") if is_instance_valid(level) else null
	var ui: Variant = view.get("_bag_ui") if is_instance_valid(view) else null
	if Time.get_ticks_msec() < _loot_at or not is_instance_valid(ui) or not (ui.get("_loot_wrap") as Control).visible:
		return
	_loot_at = Time.get_ticks_msec() + 300
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_T
		e.pressed = down
		Input.parse_input_event(e)


# 打斗期间本人画面被拉回的帧数和单帧最大距离。只读预测校正的累计量，受控位移不计。
var _drift_at := Vector3.INF
var _drift := [0, 0.0]


func _process(_delta: float) -> void:
	if _ended:
		return
	_main = get_tree().current_scene
	if _main == null or not _main.has_method("enter_from_gate") or _main.get("player") == null:
		return
	_press_loot()
	if _drift_at.is_finite():
		var applied: Vector3 = _main.get("_room_motion").get("_applied")
		var pulled := applied.distance_to(_drift_at)
		_drift_at = applied
		# 换轮会把累计量清零，那一帧不是回拉。
		if pulled > 0.01 and not applied.is_zero_approx():
			_drift[0] += 1
			_drift[1] = maxf(_drift[1], pulled)
	# 新号与满级账号都可能在进图前触发解锁演出。只确认该弹窗，不强制解除其他暂停。
	if get_tree().paused:
		var notice: Node = _main.get("hud").get("_unl")
		if is_instance_valid(notice) and notice.call("is_open"):
			# 确认后等待下一帧再读进图命令。
			notice.call("close")
			return
	# 单机必须在读取联机授权前分流，否则空房间会打断原版招式。
	if OS.has_environment("PF59B19_SOLO"):
		if not _inherit_started:
			_inherit_started = true
			_inherit_solo()
		return
	var gate: Node = _main.get("_room_gate")
	if gate != null and gate != _watched:
		_watched = gate
		gate.connect("received", _watch_recovery)
	var content := get_tree().root.get_node_or_null("Content")
	var state := str(_main.get("_room_state"))
	var level: Variant = _main.get("level")
	var map := "lobby" if gate == null else str(gate.get("map_id"))
	# 正式房里的怪物、修士也有位置。只统计真人槽，否则单人进城会被错算成多人，怪物游荡会被错报成步行。
	var others := 0
	for id: int in _main.get("_room_people"):
		if id < 40:
			others += 1
	# 两包分别计数，切换目标后仍要能发现上一张图的引用泄漏。
	var packs := [int(content.call("refcount", "map_shibuya")), int(content.call("refcount", "map_tokyo_tower"))] if content != null else [-1, -1]
	# 纽约观光同样只持有一份内容，其他路线也要检查是否泄漏了纽约包。
	# 拒绝旧包、掉线与正常撤离都必须归还旧金山引用，不能只检查其余三图。
	var sf_refs := int(content.call("refcount", "map_sfgate")) if content != null else -1
	var ny_refs := int(content.call("refcount", "map_nyc")) if content != null else -1
	var row := {
		"event": "snapshot", "state": state, "map": map, "round": _main.get("_room_round"),
		"self": _main.get("_room_self"), "others": others,
		# 成功恢复必须同时看到过中断和同步、没有输入穿透，并且现在已真正重新开放操作。
		# 在首次重新开放操作的原帧取样，不能用之后的服务端推送掩盖提前撤下挡板。
		"awake_visible": bool(_main.get("_room_awake")),
		"masked": _main.get("_room_auth").call("blocking"), "navigation": _main.get("_room_navigation"),
		"saw_block": _seen_block, "saw_sync": _seen_sync, "leaked_input": _leaked_input,
		"ready": gate != null and gate.call("can_input") and not bool(_main.get("_switching")),
		"legacy": _main.get("net") != null, "account": Profile.remote_ready(), "balance": Profile.lingshi(),
		"refs": packs[0] + packs[1] + ny_refs + sf_refs, "sf_refs": sf_refs, "packs": packs, "ny_refs": ny_refs,
		"real_way": is_instance_valid(level) and ResourceLoader.exists("res://scripts/net_v2/city_view.gd") \
			and level.has_method("activate_view") and level.get_node_or_null("CityGeometry") != null,
	}
	if map == "tokyo_tower":
		row["real_way"] = is_instance_valid(level) and level.name == "RoomTokyoTower" and level.get("_room_active") == true
	if map == "nyc":
		row["real_way"] = is_instance_valid(level) and level.name == "RoomNYC" and level.get("_room_active") == true \
			and level.get("dk") == null and level.get("raid") == null and int(_main.get("_room_combat").get("round_id")) == 0
	if map == "sfgate":
		# 只有收到首份合法楼况后才创建只读战损实例，不能把单机破坏器当作联机画面。
		var scene_sf: Node = level.get("_scene") if is_instance_valid(level) else null
		var dk_sf: Node = scene_sf.get("dk") if is_instance_valid(scene_sf) else null
		row["real_way"] = is_instance_valid(level) and level.name == "RoomSFGate" and level.get("_room_active") == true \
			and level.get("raid") == null and is_instance_valid(level.get("_raid_view")) \
			and is_instance_valid(scene_sf) and (dk_sf == null or dk_sf.get("room_authority") == true) and scene_sf.get("brk") == null
	if _tower or _shibuya or _nyc or _sf:
		row["motion"] = int(_main.get("_room_motion").get("round_id")) > 0
		if map == _target and row["motion"]:
			for id: int in _main.get("_room_targets"):
				if id >= 40:
					continue
				var point: Vector3 = _main.get("_room_targets")[id]
				if not _observed.is_finite():
					_observed = point
				_moved = _moved or point.distance_to(_observed) > 1.0
		row["displaced"] = _moved
	# 切图、重连和恢复后各采一次，避免测试探针在每帧深拷贝整份账号。
	if row["ready"] and row["account"]:
		if _profile_round != int(row["round"]):
			var view := Profile.remote_inherit()
			var book := InheritStore.data()
			var owned: Dictionary = view.get("owned", {})
			var zeus: Dictionary = owned.get("leishen_zeus", {})
			# 周序号随时间变，只核对本周的三个计数。服务端时间要跟着账号一起到。
			_profile_check = {
				"diamonds": Profile.diamonds(), "stash_cap": Profile.stash_cap(), "garage": Profile._field("garage", []),
				"week": (Profile._field("weekly", []) as Array).slice(1), "clock": Profile.remote_now_ms() > 0,
				"chain": Profile.remote_fajue().get("chain", []),
				"starter": owned.get("hualong", {}), "granted": view.get("granted", false),
				"bound": view.get("bound", ""),
				"page_bound": book.get("bound", ""), "draws": view.get("draws", -1),
				"zeus": zeus, "has_zeus": owned.has("leishen_zeus"),
			}
			_profile_round = int(row["round"])
		row["profile_check"] = _profile_check
	else:
		_profile_round = -1
	# 原席到期后必须提供可操作的按钮，只出现 closed 状态不足以证明用户能重新进入。
	if state == "closed":
		var overlay: Node = _main.get("_room_auth")
		var retry_btn := overlay.get("_rejoin") as Button
		var exit_btn := overlay.get("_quit") as Button
		row["choices"] = is_instance_valid(retry_btn) and retry_btn.is_visible_in_tree() and not retry_btn.disabled \
			and is_instance_valid(exit_btn) and exit_btn.is_visible_in_tree() and not exit_btn.disabled
		if row["choices"]:
			row["failure"] = overlay.get("_message").text
	var line := JSON.stringify(row)
	if line != _last:
		_last = line
		_report(row)
	if _gap_watch >= 0 and int(row.round) > _gap_watch and map == "sfgate" and is_instance_valid(level):
		var now := Time.get_ticks_msec()
		if _gap_last < 0:
			_gap_last = now
		if now - _gap_last > 2300:
			_gap_watch = -1
		else:
			var rider := _main.get("player") as Player
			var pos := rider.global_position
			if pos.y > 1.0 and now - _gap_last < 950:
				var scene := level.get("_scene") as Node
				var previous: Vector3 = scene.get("_last")
				var cap: float = scene.call("y_cap", Vector3(pos.x, minf(previous.y, pos.y), pos.z))
				_report({"event": "gap-frame", "ms": now - _gap_last, "ready": row.ready, "nav": row.navigation,
					"previous": str(previous), "cap": cap, "here": scene.call("y_cap", pos), "bumps": scene.get("ceil_bumps"),
					"y": pos.y, "speed": rider.velocity.y, "ground": rider.is_on_floor(),
					"floor": level.call("floor_at", pos.x, pos.z, pos.y)})
	var command := _read_command()
	# 从仍在的桥板面向相邻断口，测试指令只给相机朝向，不写玩家坐标或速度。
	# 本路线使用隔离信箱定时按键，不直接向房间注入位移。
	if command == "inherit-climb":
		_inherit_climb()
		return
	if command.begins_with("inherit/"):
		_inherit_play(JSON.parse_string(command.trim_prefix("inherit/")))
		return
	# 隔离房以服务端已恢复的落点对齐两端，避免把测试摆位误报为超速移动。
	if command == "giant-pause":
		_main.get("_room_motion").call("set_enabled", false)
		_report({"event": "giant-pause"})
		return
	if command.begins_with("giant-place/"):
		var spot: Dictionary = JSON.parse_string(command.trim_prefix("giant-place/"))
		var moving: RefCounted = _main.get("_room_motion")
		if map == "city" and int(spot.round) == int(row.round):
			moving.call("_place", int(spot.tick), Vector3(spot.x, spot.y, spot.z), _main.get("player"), _main.get("cam"))
			# 热视线沿镜头负 Z 轴瞄准，保留正式按键与服务器部位球命中检测。
			var giant_cam := _main.get("cam") as CameraRig
			giant_cam.yaw = 0.0
			giant_cam.pitch = 0.0
			moving.call("set_enabled", true)
			# 只读取普攻本会追向的目标和距离，便于排查部位球与脚点不同导致的移动拒绝。
			var melee_id := int(_main.call("_room_pick", 35.5))
			var foe: Array = _main.call("_room_foe", melee_id) if melee_id >= 0 else []
			var gap_to_foe := (_main.get("player") as Player).center().distance_to(foe[0]) if not foe.is_empty() else 0.0
			var part_rows := {}
			for giant: Node in get_tree().get_nodes_in_group("room_boss"):
				giant.call("_place_parts")
				for part_name: String in giant.parts:
					var ball: Node3D = giant.parts[part_name]
					part_rows[part_name] = [ball.global_position.x, ball.global_position.y, ball.global_position.z, ball.get("body_r")]
			_report({"event": "giant-place", "round": row.round, "melee": melee_id, "gap": gap_to_foe, "parts": part_rows})
		return
	# 重领仍经本人传输层提交已经撤下的编号，只有收到服务端拒绝才算验证到去重。
	if command.begins_with("giant-repeat/"):
		var loot: Node = level.get("_raid_view")
		var sent := bool(loot.get("transport").call("pick", loot.get("rid"), command.trim_prefix("giant-repeat/")))
		_report({"event": "giant-repeat", "sent": sent})
		return
	if command.begins_with("cross-gap/"):
		_sample_gap(float(command.get_slice("/", 1)))
		return
	match command:
		"ledger":
			_report({"event": "ledger", "book": _lo_book()})
		"spend":
			var page := Loadout.new()
			add_child(page)
			var notes: Array[String] = []
			var fail := await _check_spend(page, notes)
			_report({"event": "spend", "book": _lo_book(), "fail": fail, "warnings": page.get("_msg"), "notes": notes})
			page.queue_free()
		"enter":
			_result(command, bool(_main.call("enter_from_gate", _target)))
		"flight":
			_result(command, bool(_main.call("enter_from_sky", _target)))
		"jump":
			_sample_jump()
		"lift":
			# 入场已就绪时脚底仍可能在下落。空格只在着地帧触发起跳，不应把空中的按键算成失败。
			var hero_lift := _main.get("player") as Player
			var limit := Time.get_ticks_msec() + 2200
			await get_tree().process_frame
			while hero_lift.st == Player.St.GROUND and not hero_lift.is_on_floor() and Time.get_ticks_msec() < limit:
				await get_tree().process_frame
			var grounded := hero_lift.is_on_floor()
			var before := int(hero_lift.st)
			Input.action_press("jump")
			for i in 3:
				await get_tree().process_frame
			Input.action_release("jump")
			_report({"event": "lift-input", "grounded": grounded, "before": before, "after": int(hero_lift.st),
				"allowed": _main.call("_room_combat_allowed"), "height": hero_lift.global_position.y})
		"search":
			_sample_search()
		"equip-ice", "equip-sword":
			_prepare_spell(command.trim_prefix("equip-"))
		"ride-move", "ride-state":
			_sample_ride(command == "ride-move")
		"transform", "inspect-form":
			_sample_form(command == "transform")
		"wind-run":
			_sample_wind()
		"counter-j":
			_sample_counter()
		"brawl-j":
			_sample_brawl()
		"combo-j", "combo-mouse":
			_sample_combo(command == "combo-mouse")
		"branch-left", "branch-right", "branch-up", "branch-down":
			_sample_branch({"branch-left": &"move_left", "branch-right": &"move_right", "branch-up": &"move_forward", "branch-down": &"move_back"}[command])
		"combo-chase":
			_sample_combo(false, 15)
		"drift-on":
			_drift_at = _main.get("_room_motion").get("_applied")
			_drift = [0, 0.0]
			_report({"event": "drift-on"})
		"drift-off":
			_drift_at = Vector3.INF
			_report({"event": "drift", "frames": _drift[0], "max": _drift[1]})
		"ground-state":
			# 两次都按当前本机姿态记录，避免把测试脚本主动跳跃当作普攻自动起空。
			var local_hero := _main.get("player") as Player
			_report({"event": "ground-state", "ground": local_hero.st == Player.St.GROUND,
				"air": local_hero.st == Player.St.AIR, "realm": local_hero.realm_idx})
		"gather-down", "gather-up":
			# 拆开按下与抬起，由正式房回执决定何时结束，避免按一个固定帧数错过自动觉醒。
			# 在命令抵达的原帧直接按下，覆盖同步已到但画面尚未刷新的输入窗口。
			var focus_sync: RefCounted = _main.get("_room_combat")
			var behind := int(focus_sync.get("_latest")) - int(focus_sync.get("render_tick"))
			var focus_key := InputEventKey.new()
			focus_key.physical_keycode = KEY_V
			focus_key.keycode = focus_key.physical_keycode
			focus_key.window_id = get_window().get_window_id()
			focus_key.pressed = command.ends_with("-down")
			var old_focus: String = _main.get("_room_combat").get("focus")
			_observing_key = focus_key.keycode
			_key_delivered = false
			Input.parse_input_event(focus_key)
			Input.flush_buffered_events()
			if not _key_delivered:
				get_tree().root.push_input(focus_key, true)
			_observing_key = KEY_NONE
			_report({"event": "focus-key", "focus": old_focus, "pressed": Input.is_physical_key_pressed(focus_key.keycode),
				"behind": behind, "phase": focus_sync.get("phase"), "result": focus_sync.get("result"), "hold": _main.get("_room_hold"),
				"air": (_main.get("player") as Player).st == Player.St.AIR, "delivered": _key_delivered,
				"allowed": _main.call("_room_combat_allowed")})
		"awake-state":
			# 重连必须恢复本席剩余时间，不能只看服务端标志或沿用旧场景特效。
			var owner_avatar := _main.get("player") as Player
			_report({"event": "awake-state", "active": _main.get("_room_awake"), "left": owner_avatar.air.awake_t})
		"jab", "awaken", "finale", "quake", "spell", "dragon", "heat", "breath", "qi", "volt", "skill-z", "blade-q", "blade-r":
			_sample_cast(command)
		"inspect-giant":
			# 节点在死亡后仍可保留，须取实际可见性、代次、遗藏标记和行囊装备号来判定画面。
			var giant := level.get("_giant_view") as Node3D
			var raid_ui: Node = level.get("_raid_view")
			var markers := []
			var gear := []
			for marker: String in raid_ui.get("_tags"):
				if marker.begins_with("drop:") and raid_ui.get("_tags")[marker].is_visible_in_tree():
					markers.append(marker.trim_prefix("drop:"))
			for item: Dictionary in raid_ui.get("bag"):
				if item.has("uid"):
					gear.append(item.uid)
			_report({"event": "giant", "round": row.round, "birth": level.get("_giant_birth"),
				"visible": is_instance_valid(giant) and giant.is_visible_in_tree(),
				"hp": giant.get("hp") if is_instance_valid(giant) else -1,
				"phase": giant.get("phase") if is_instance_valid(giant) else -1,
				"markers": markers, "gear": gear})
		"observe":
			var view: Node = level.get("_raid_view")
			var damage: RefCounted = level.get("_room_damage")
			# 复原属于新的战损代，空的全量基线序号可以为零；取已发布时钟与代次才能排除尚未同步。
			_report({"event": "observe", "bag": (view.get("bag") as Array).size(),
				"generation": damage.get("_generation"), "applied": damage.get("last_tick"), "installed": damage.get("_ready"),
				"seq": damage.get("last_seq"), "giant": is_instance_valid(level.get("_giant_view")),
				"round": _main.get("_room_round")})
		"exhaust":
			_sample_exhaustion()
		"ram-flight":
			_sample_ram()
		"track-peer":
			_watch_peer = true
			_sample_peer()
		"stop-peer":
			_watch_peer = false
		"walk", "maneuver":
			_sample_motion(command == "maneuver")
		# 同房两席可以处于不同地图，直接读当前主场景和包引用验证各自的状态。
		"pops":
			# 用正式飘字池的计数捕获延迟绘制，单独收到伤害包不能算样式已生效。
			_report({"event": "pops", "total": Vfx.DMG_POP.n_spawned, "critical": Vfx.DMG_POP.n_crit})
		"aid-view":
			_report(_aid_view(level))
		"aid-frame":
			# 只在隔离工程借观察相机近看已生成的助战。保留正式的木偶、名牌、界面和后处理。
			var original := get_viewport().get_camera_3d()
			var observer := Camera3D.new()
			var puppets: Dictionary = _main.get("_room_actors").get("_nodes")
			var badge: Label3D
			for unit: Node3D in puppets.values():
				for child: Node in unit.get_children():
					if child is Label3D and child.is_visible_in_tree() and child.text.begins_with("助战 · "):
						badge = child
						break
				if is_instance_valid(badge):
					break
			if not is_instance_valid(badge):
				observer.free()
				_report({"event": "error", "message": "拍摄时找不到助战木偶"})
				return
			add_child(observer)
			observer.make_current()
			for i in 3:
				if is_instance_valid(badge):
					var center := badge.global_position - Vector3.UP * 0.75
					observer.global_position = center + Vector3(0.0, 1.0, 3.8)
					observer.look_at(center)
				await RenderingServer.frame_post_draw
			var jpg := get_viewport().get_texture().get_image().save_jpg_to_buffer(0.88)
			original.make_current()
			observer.queue_free()
			_report({"event": "aid-frame", "jpg": Marshalls.raw_to_base64(jpg)})
		"watch-gap":
			_gap_watch = int(row.round)
			_gap_last = -1
			_report({"event": "gap-watch"})
		"step-eye":
			# 静止席没有已发送的移动末样，站位后要经过真实输入才能核验位置校正与拾取。
			Input.action_press("move_forward")
			await get_tree().create_timer(0.15).timeout
			Input.action_release("move_forward")
			await get_tree().process_frame
			_report({"event": "eye-step"})
		"inspect-eye":
			# 只读取当前场景的模型与桥板，避免把收到事件当成已经呈现。
			var lens: Node = level.get("_yuantong") if map == "sfgate" and is_instance_valid(level) else null
			var terrain: Node = level.get("_terrain") if is_instance_valid(lens) else null
			var eye := lens.get("_eye") as Node3D if is_instance_valid(lens) else null
			var bridge := terrain.get("_deck") as Node if is_instance_valid(terrain) else null
			var fallen := 0
			if is_instance_valid(bridge):
				for cell: Dictionary in bridge.get("cells"):
					if int(cell.st) in [2, 3]:
						fallen += 1
			var seen_eye := is_instance_valid(eye) and eye.is_visible_in_tree() and int(lens.get("_rid")) == int(row.round)
			# 同时核对看见的私有掉落、已装入的物品和实际位置，用于区分下行、寻路和入账失败。
			var avatar_pos := (_main.get("player") as Node3D).global_position
			var loot_ui := level.get("_raid_view") as Node if is_instance_valid(lens) else null
			var count_drops := 0
			var count_items := 0
			if is_instance_valid(loot_ui):
				for marker_key: String in loot_ui.get("entries"):
					if marker_key.begins_with("drop:"):
						count_drops += 1
				count_items = loot_ui.get("bag").size()
			# 客户端碰撞与服务端落脚面须各取一次，才能分辨断口不一致还是原席带着旧下落速度。
			var foot := _main.get("player") as Player
			_report({"event": "eye", "round": row.round, "visible": seen_eye, "fallen": fallen,
				"floor": level.call("floor_at", avatar_pos.x, avatar_pos.z, avatar_pos.y),
				"nearby": (_main.get("_room_actors").get("_nodes") as Dictionary).keys(),
				"deckY": level.call("floor_at", avatar_pos.x, avatar_pos.z, 100.0),
				"ground": foot.is_on_floor(), "velocity": foot.velocity.y,
				"pos": [avatar_pos.x, avatar_pos.y, avatar_pos.z], "drops": count_drops, "bag": count_items,
				"hp": eye.get("hp") if seen_eye else 0, "phase": eye.get("phase") if seen_eye else 0})
		"inspect-zhuyin":
			# 只读实际画出来的龙、塔和本人掉落，收到消息不算已经呈现。
			var mirror: Node = level.get_node_or_null("ZhuyinView") if map == "tokyo_tower" and is_instance_valid(level) else null
			var dragon: Node3D = mirror.get("body") if is_instance_valid(mirror) else null
			var alive := is_instance_valid(dragon) and dragon.is_visible_in_tree() and int(mirror.get("_round")) == int(row.round)
			var bag_view: Node = level.get("_raid_view") if is_instance_valid(mirror) else null
			var mine := 0
			if is_instance_valid(bag_view):
				for marker_key: String in bag_view.get("entries"):
					if marker_key.begins_with("drop:"):
						mine += 1
			var me := (_main.get("player") as Node3D).global_position
			var at := dragon.global_position if alive else Vector3.ZERO
			_report({"event": "zhuyin", "round": row.round, "visible": alive, "cut": bool(mirror.get("_cut")) if is_instance_valid(mirror) else false,
				"hp": dragon.get("hp") if alive else 0, "phase": dragon.get("phase") if alive else -1, "at": [at.x, at.y, at.z],
				"pos": [me.x, me.y, me.z], "drops": mine, "bag": (bag_view.get("bag") as Array).size() if is_instance_valid(bag_view) else 0})
		"inspect-tokyo-raid", "inspect-sf-raid", "inspect-city-raid":
			# 要求真实客户端已经渲染本轮阵位，不能只从服务端读到出口就判定已接通。
			var raid_ui: Node = level.get("_raid_view") if map == _target and map in ["tokyo_tower", "sfgate", "city"] and is_instance_valid(level) else null
			var displayed: Array = []
			if is_instance_valid(raid_ui) and int(raid_ui.get("rid")) == int(row.round):
				var tags: Dictionary = raid_ui.get("_tags")
				for key: String in raid_ui.get("_gates"):
					var tag := tags.get(key) as Label3D
					if is_instance_valid(tag) and tag.is_visible_in_tree():
						displayed.append(key)
			# 近席战斗还要在实际画面看到当轮首领名和血条，避免只验证服务器有首领。
			var hint: Label = raid_ui.get("_tip") if is_instance_valid(raid_ui) else null
			# 涩谷也须核实同一轮次的亮门已经实际绘出，避免把直接回厅当作带出。
			var kind := "sf-raid" if map == "sfgate" else ("city-raid" if map == "city" else "tokyo-raid")
			_report({"event": kind, "round": row.round, "gates": displayed,
				"caption": hint.text if is_instance_valid(hint) and hint.is_visible_in_tree() else ""})
		"inspect-map":
			row["event"] = "inspection"
			_report(row)
		"enter-city":
			_result(command, bool(_main.call("enter_from_gate", "city")))
		"unsupported-map":
			_result(command, bool(_main.call("enter_from_sky", "unknown_map")))
		"nyc-walk":
			_sample_nyc_walk()
		"unsupported":
			# 旧金山已纳入联验，负例要使用真正不存在的图，避免误触有效入口。
			_result(command, bool(_main.call("enter_from_gate", "unknown_map")))
		"return":
			_main.call("_return_to_hall")
		"quit-button":
			# 在退出当帧采样，否则引擎已经停止，无法区分正式按钮与测试进程被强制回收。
			var overlay: Node = _main.get("_room_auth")
			var quit_btn := overlay.get("_quit") as Button
			if not is_instance_valid(quit_btn) or not quit_btn.is_visible_in_tree() or quit_btn.disabled:
				_report({"event": "error", "message": "退出游戏按钮不可用"})
				return
			var clicks := [0]
			overlay.connect("exit_requested", func(): clicks[0] += 1)
			_ended = true
			quit_btn.pressed.emit()
			quit_btn.pressed.emit()
			_report({"event": "left", "exit_count": clicks[0], "state": _main.get("_room_state"),
				"released": _main.get("_room_transport") == null and _main.get("_room_gate") == null,
				"navigation": _main.get("_room_navigation")})
		"rejoin-button", "double-rejoin":
			# 走正式按钮的按下信号与防重复逻辑，避免直接调用主场景掩盖界面断链。
			var button := _main.get("_room_auth").get("_rejoin") as Button
			if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
				button.pressed.emit()
				# 仅失效复测模拟同帧连点，不从探针接管房间的去重规则。
				if command == "double-rejoin":
					button.pressed.emit()
			else:
				_report({"event": "error", "message": "重新连接按钮未显示"})
		"retry":
			_main.call("_retry_room")
		"done":
			_ended = true
			_main.get("_room_transport").leave()
			_report({"event": "left"})
			if not OS.has_feature("web"):
				get_tree().quit()


# 从图书馆门前真实步行再松开，停稳后对照脚底和服务端站位，不通过探针移动角色。
func _sample_nyc_walk() -> void:
	var avatar := _main.get("player") as Player
	var level: Node = _main.get("level")
	var p0 := avatar.global_position
	Input.action_press("move_forward")
	await get_tree().create_timer(0.65).timeout
	Input.action_release("move_forward")
	await get_tree().create_timer(0.6).timeout
	var p := avatar.global_position
	_report({"event": "nyc-walk", "moved": p.distance_to(p0), "x": p.x, "y": p.y, "z": p.z,
		"floor": float(level.call("floor_at", p.x, p.z, p.y)), "grounded": avatar.st == Player.St.GROUND})


func _read_command() -> String:
	if _page != null:
		return str(_page.call("next"))
	if _mailbox.is_empty() or not FileAccess.file_exists(_mailbox):
		return ""
	var command := FileAccess.get_file_as_string(_mailbox).strip_edges()
	if DirAccess.remove_absolute(_mailbox) != OK:
		return ""
	return command


func _result(command: String, accepted: bool) -> void:
	# 门被拒绝时直接带回当时的前置条件，避免只留下下载引用超时。
	if command == "enter" and not accepted:
		_report({"event": "command", "command": command, "accepted": false,
			"paused": get_tree().paused, "switching": _main.get("_switching"),
			"panel": _main.get("level_ui").call("is_open"), "lock": _main.call("hard_level_lock", _target)})
		return
	_report({"event": "command", "command": command, "accepted": accepted})


func _report(row: Dictionary) -> void:
	if _page != null:
		_page.call("event", JSON.stringify(row))
	else:
		print("PF42A4 " + JSON.stringify(row))

# 通过现有输入与角色控制器驱动，不写角色坐标或网络确认号。
# 只按正式飞行键。等权威蓝量下行，让飞行控制器自行脱力，不能把手动按键俯冲当作脱力成功。
func _sample_exhaustion() -> void:
	var avatar := _main.get("player") as Player
	var motion: RefCounted = _main.get("_room_motion")
	var previous: Vector3 = motion.get("_applied")
	var before := int(avatar.flight.stat.stalls)
	var low := avatar.mp
	var height := avatar.global_position.y
	var peak := height
	var corrections := 0
	var diving := false
	var grounded := false
	var deadline := Time.get_ticks_msec() + 9000
	avatar.toggle_flight()
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		low = minf(low, avatar.mp)
		peak = maxf(peak, avatar.global_position.y)
		diving = diving or avatar.st == Player.St.DIVE
		var applied: Vector3 = motion.get("_applied")
		if applied != previous:
			corrections += 1
		previous = applied
		if int(avatar.flight.stat.stalls) > before and avatar.st == Player.St.GROUND and (avatar.is_on_floor() or avatar._touching_floor()):
			grounded = true
			break
	_report({"event": "exhaust", "stalls": int(avatar.flight.stat.stalls) - before, "low": low,
		"rise": peak - height, "landed": grounded, "diving": diving, "correctedFrames": corrections})


# PV-05 要观察实际开洞和下行战损。只按键和转向，不指定楼号、坐标或强制破坏。
func _sample_ram() -> void:
	var avatar := _main.get("player") as Player
	var camera := _main.get("cam") as CameraRig
	var motion: RefCounted = _main.get("_room_motion")
	var city: Node = _main.get("level")
	var prediction: RefCounted = city.get("_ram")
	var damage: RefCounted = city.get("_room_damage")
	var start_seq := int(damage.get("last_seq"))
	var first := avatar.global_position
	var holes := {}
	var rollbacks := 0
	var waiting := false
	var peak := 0.0
	var frames := 0
	var max_delta := 0.0
	var prev: Vector3 = motion.get("_applied")
	var start := Time.get_ticks_msec()
	var high := first.y
	var sprint := InputEventAction.new()
	sprint.action = "sprint"
	camera.yaw = PI * 0.5
	camera.pitch = CameraRig.PITCH_MAX
	avatar.toggle_flight()
	Input.action_press("move_forward")
	while Time.get_ticks_msec() - start < 5300:
		await get_tree().process_frame
		var elapsed := Time.get_ticks_msec() - start
		camera.yaw = PI * 0.5
		camera.pitch = CameraRig.PITCH_MAX if high < first.y + 36.0 else CameraRig.PITCH_DEFAULT
		if not sprint.pressed and elapsed > 1450:
			sprint.pressed = true
			Input.parse_input_event(sprint)
		high = maxf(high, avatar.global_position.y)
		peak = maxf(peak, avatar.velocity.length())
		# 撞墙撤销不走平滑校正的累计值，另查是否进入拒绝或超时的退让间隔。
		var rejected := float(prediction.get("_wait")) > 0.0
		if rejected and not waiting:
			rollbacks += 1
		waiting = rejected
		for hole in prediction.get("holes"):
			holes[hole.get_instance_id()] = true
		var current: Vector3 = motion.get("_applied")
		var difference := current.distance_to(prev)
		if difference > 0.001:
			frames += 1
			max_delta = maxf(max_delta, difference)
		prev = current
	Input.action_release("move_forward")
	var stop := InputEventAction.new()
	stop.action = "sprint"
	Input.parse_input_event(stop)
	# 抬键后仍有末包在途，覆盖最长 0.65 秒预览撤销窗口。
	var settle := Time.get_ticks_msec() + 850
	while Time.get_ticks_msec() < settle:
		await get_tree().process_frame
		var stopping := float(prediction.get("_wait")) > 0.0
		if stopping and not waiting:
			rollbacks += 1
		waiting = stopping
		var last_delta := (motion.get("_applied") as Vector3).distance_to(prev)
		if last_delta > 0.001:
			frames += 1
			max_delta = maxf(max_delta, last_delta)
		prev = motion.get("_applied")
	_report({"event": "ram-flight", "rollbacks": rollbacks, "peak": peak, "high": high, "start": first.y, "holes": holes.size(),
		"applied": int(damage.get("last_seq")) - start_seq, "frames": frames, "max": max_delta,
		"meters": avatar.global_position.distance_to(first)})


# 只在受控双席复测窗口采样真实的另一席模型。标签是最新目标，不等于已绘制的角色。
func _sample_peer() -> void:
	const Motion := preload("res://scripts/net_v2/motion.gd")
	var actors := _main.get("_room_actors") as Node
	var peer := -1
	for id: int in _main.get("_room_people"):
		if id < 40 and id != int(_main.get("_room_self")):
			peer = id
			break
	var prev := Vector3.INF
	var last := Time.get_ticks_usec()
	var end := last + 26000000
	var missing := 0
	var gaps: Array[float] = []
	var frames: Array[float] = []
	var pending_since := 0
	var slow := 0
	var targets := 0
	var prior_target := Vector3.INF
	var period: float = _main.get("_room_motion").get("wrap_period")
	# 纽约名牌另做平滑，不能拿它当模型目标。只统计已交给表现层的位置，另记目标变化步距。
	var observer := _main.get("player") as Node3D
	var points: Dictionary = _main.get("_room_targets")
	var bands := {}
	for key in ["near", "mid", "far"]:
		var samples: Array[float] = []
		var steps: Array[float] = []
		bands[key] = {"follow": samples, "targetTicks": steps, "changes": 0, "slow": 0, "maxMeters": 0.0}
	var pending_band := ""
	var prior_band := ""
	var prior_tick := 0
	_report({"event": "tracking", "peer": peer, "actor": is_instance_valid(actors)})
	while _watch_peer and Time.get_ticks_usec() < end and is_instance_valid(actors):
		await get_tree().process_frame
		if not is_instance_valid(actors):
			break
		var now := Time.get_ticks_usec()
		frames.append((now - last) * 0.001)
		last = now
		var visual := actors.get("_nodes").get(peer) as Node3D
		var tag := _main.get("_room_people").get(peer) as Label3D
		if not is_instance_valid(visual) or not visual.is_visible_in_tree() or not is_instance_valid(tag) or not points.has(peer):
			missing += 1
			pending_since = 0
			prior_target = Vector3.INF
			prior_band = ""
			prev = Vector3.INF
			continue
		var pos := visual.global_position
		var target: Vector3 = points[peer] - Vector3.UP * 2.0
		# 兴趣分档只看水平最短环距，不能把飞行高度或跨缝换像算成远离。
		var origin := observer.global_position
		var delta := Motion.nearest(target, origin, period) - origin
		var d2 := delta.x * delta.x + delta.z * delta.z
		var band := "near" if d2 <= 150.0 * 150.0 else "mid" if d2 <= 400.0 * 400.0 else "far"
		if target != prior_target:
			bands[band].maxMeters = maxf(bands[band].maxMeters, sqrt(d2))
			var tick := int(_main.get("_room_tick"))
			if band == prior_band:
				bands[band].targetTicks.append(float(tick - prior_tick))
			prior_tick = tick
			prior_band = band
			bands[band].changes += 1
			targets += 1
			prior_target = target
		var off := Motion.nearest(target, pos, period) - pos
		# 等待归到首次超出 25 厘米的那一档，跨档不重置；仅换周期像不代表模型跟上。
		if pending_since > 0 and (Motion.nearest(pos, prev, period) != prev or off.length_squared() <= 0.0625):
			var ms := (now - pending_since) * 0.001
			gaps.append(ms)
			bands[pending_band].follow.append(ms)
			if ms >= 100.0:
				slow += 1
				bands[pending_band].slow += 1
			pending_since = 0
		if pending_since == 0 and off.length_squared() > 0.0625:
			pending_since = now
			pending_band = band
		prev = pos
	for row: Dictionary in bands.values():
		row.follow.sort()
		row.targetTicks.sort()
		row.follow = _frame_stats(row.follow)
		row.targetTicks = _frame_stats(row.targetTicks)
	frames.sort()
	gaps.sort()
	_report({"event": "peer-sample", "peer": peer, "missing": missing, "changes": targets, "slow": slow,
		"bands": bands, "period": period, "pendingBand": pending_band if pending_since > 0 else "",
		"frames": _frame_stats(frames), "follow": _frame_stats(gaps), "pendingMs": (last - pending_since) * 0.001 if pending_since > 0 else 0.0})


func _frame_stats(v: Array[float]) -> Dictionary:
	var n := v.size()
	if n == 0:
		return {"n": 0}
	return {"n": n, "p50": v[int(n * 0.5)], "p95": v[int(n * 0.95)], "p99": v[int(n * 0.99)], "max": v[-1]}


func _sample_motion(maneuver: bool) -> void:
	var avatar := _main.get("player") as Player
	var camera := _main.get("cam") as CameraRig
	var motion: RefCounted = _main.get("_room_motion")
	var start := avatar.global_position
	var frames: Array[float] = []
	var previous := Time.get_ticks_usec()
	var peak := 0.0
	# 记录本机蓝量与移动采样，联验时另从服务器读取同席余额。
	var initial_mp := avatar.mp
	var dive_peak := 0.0
	var cruise := 0.0
	var correction := 0.0
	var first := previous
	var blink := false
	var latency := -1.0
	var prev_correction: Vector3 = motion.get("_applied")
	# 只在操作样本内取标量，落地后的镜头和慢动作反馈必须不拖慢物理步。
	var min_scale := Engine.time_scale
	var slam_fx := 0.0
	var corrected_frames := 0
	var highest := start.y
	var wraps := 0
	var city_level: Node = _main.get("level")
	Input.action_press("move_forward")
	# 记录高速时真实转角，避免把降速漂移或校正位移误当作急转。
	var turn_degrees := 0.0
	var turned := false
	var heading := Vector3.ZERO
	var yaw := camera.yaw
	var landed := false
	for phase in (8 if maneuver else 5):
		# 高速改变航向后松键，再用真实飞行键落地。不能靠修改坐标绕开俯冲校验。
		if phase == 5:
			yaw = camera.yaw + PI * 0.5
			Input.action_press("move_forward")
		if phase == 6:
			Input.action_release("move_forward")
			var stop := InputEventAction.new()
			stop.action = "sprint"
			Input.parse_input_event(stop)
		if phase == 7:
			avatar.toggle_flight()
		if phase == 4:
			Input.action_release("move_forward")
			blink = avatar.blink()
		if phase == 1:
			Input.action_release("move_forward")
			avatar.toggle_flight()
		if phase == 2:
			Input.action_press("move_forward")
		if phase == 3:
			var sprint := InputEventAction.new()
			sprint.action = "sprint"
			sprint.pressed = true
			Input.parse_input_event(sprint)
		var until := Time.get_ticks_usec() + int([600000, 550000, 1400000, 750000, 220000, 650000, 400000, 2200000][phase])
		# 抬头转平飞时有实际转向损速，按物理步等待重新加速到巡航，最长再观察 1.25 秒。
		# 限定在巡航阶段读速度，不用下一阶段的疾遁补数。其余阶段保持原路线，东京不延长疾遁。
		var cruise_end := Engine.get_physics_frames() + ceili(1.85 * Engine.physics_ticks_per_second)
		var cruise_limit := cruise_end + ceili(1.25 * Engine.physics_ticks_per_second)
		var cruise_deadline := Time.get_ticks_usec() + 5000000
		# 东京有外墙。从出生点朝图心飞，留足真实加速时间，避免撞墙清速后才测疾遁。
		if (_tower or _nyc or _sf) and phase == 3:
			until += 850000
		if _shibuya and phase == 3:
			until += 2200000
		while Time.get_ticks_usec() < (cruise_deadline if phase == 2 else until):
			if phase == 2:
				var step := Engine.get_physics_frames()
				if step >= cruise_limit or (step >= cruise_end and avatar.st == Player.St.FLY and cruise >= 249.0):
					break
			if phase >= 1:
				# 先竖直爬升，随后平飞。持续朝上会正常触发 560 米返厅，无法验证原图断线恢复。
				camera.pitch = CameraRig.PITCH_MAX if phase < 3 else CameraRig.PITCH_DEFAULT
			if (_tower or _nyc or _sf) and phase >= 1 and phase < 5:
				camera.yaw = atan2(start.x, start.z)
				# 纽约高楼比东京密集，沿大道爬高后再转平飞，同时给两图的高空出口留出制动距离。
				if _nyc:
					camera.yaw = PI
				# 旧金山 420 米触发离图，预留由爬升到平飞的过渡高度。
				if highest >= (235.0 if _sf else 425.0 if _nyc else 330.0):
					camera.pitch = CameraRig.PITCH_DEFAULT
			if _shibuya and phase >= 1:
				# 涩谷高过 360 米会主动返厅，留出从爬升转平飞的制动高度。
				if highest >= 170.0:
					camera.pitch = CameraRig.PITCH_DEFAULT
				if phase < 5:
					camera.yaw = PI * 0.5
			if phase >= 5:
				camera.yaw = yaw
			await get_tree().process_frame
			if phase == 5 and avatar.velocity.length() > 100.0 and heading.length_squared() > 0.9:
				turn_degrees = maxf(turn_degrees, rad_to_deg(heading.angle_to(avatar.velocity)))
				turned = turned or heading.dot(avatar.velocity.normalized()) < 0.5
			min_scale = minf(min_scale, Engine.time_scale)
			if phase == 7:
				landed = avatar.st == Player.St.GROUND
				slam_fx = maxf(slam_fx, Clock.slowmo_k())
			var now := Time.get_ticks_usec()
			frames.append((now - previous) / 1000.0)
			previous = now
			if latency < 0 and avatar.global_position.distance_to(start) > 0.08:
				latency = (now - first) / 1000.0
			var applied: Vector3 = motion.get("_applied")
			if applied != prev_correction:
				corrected_frames += 1
			highest = maxf(highest, avatar.global_position.y)
			if _shibuya:
				wraps = int(city_level.get("wraps"))
			correction = maxf(correction, applied.distance_to(prev_correction))
			prev_correction = applied
			if phase == 2 and avatar.st == Player.St.FLY and not avatar.flight.burn:
				cruise = avatar.velocity.length()
			# 俯冲会超过平飞上限，必须分开统计，避免用坠落速度代替疾遁验收。
			if phase == 7:
				dive_peak = maxf(dive_peak, avatar.velocity.length())
			elif phase == 3:
				# 用疾遁时最后的实际朝向对比，瞬身收招帧速度可能已清零。
				if avatar.velocity.length() > 100.0:
					heading = avatar.velocity.normalized()
				peak = maxf(peak, avatar.velocity.length())
	Input.action_release("move_forward")
	var release := InputEventAction.new()
	release.action = "sprint"
	Input.parse_input_event(release)
	frames.sort()
	_report({"event": "motion", "realm": avatar.realm_idx, "ack": motion.get("_processed"),
		"mana": [initial_mp, avatar.mp], "meters": start.distance_to(avatar.global_position), "peak": peak, "divePeak": dive_peak, "cruise": cruise,
		"minTimeScale": min_scale, "slamFx": slam_fx,
		"wraps": wraps, "highest": highest, "correctedFrames": corrected_frames,
		"turned": turned, "turnDegrees": turn_degrees, "landed": landed, "blink": blink, "maxCorrection": correction, "firstMs": latency, "frames": _frame_stats(frames), "p95": frames[int(frames.size() * 0.95)]})


func _sample_jump() -> void:
	# F 起飞不会经过地面空格的重力与空战托举，分别用两位角色的真实跳跃键验证这一段。
	var avatar := _main.get("player") as Player
	var camera := _main.get("cam") as CameraRig
	var motion: RefCounted = _main.get("_room_motion")
	await get_tree().create_timer(0.45).timeout
	var pitch := camera.pitch
	var start := avatar.global_position.y
	var last: Vector3 = motion.get("_applied")
	var top := start
	var correction := 0.0
	var lifted := false
	var frames := 0
	var since := Time.get_ticks_msec()
	# 角色在渲染步读取刚按下的状态，定时器回调位于步尾，必须在下一步角色执行之前按键。
	await get_tree().process_frame
	Input.action_press("jump")
	while Time.get_ticks_msec() - since < 2800:
		await get_tree().process_frame
		frames += 1
		if frames == 3:
			Input.action_release("jump")
		var applied: Vector3 = motion.get("_applied")
		correction = maxf(correction, applied.distance_to(last))
		last = applied
		top = maxf(top, avatar.global_position.y)
		if avatar.st == Player.St.AIR:
			lifted = true
			# 不靠坐标写回制造落地。悬停后低头前进，确认实际触地并回到步行。
			camera.pitch = CameraRig.PITCH_MIN
			if Time.get_ticks_msec() - since > 900:
				Input.action_press("move_forward")
		elif lifted:
			Input.action_release("move_forward")
	Input.action_release("jump")
	Input.action_release("move_forward")
	camera.pitch = pitch
	# 起跳期间观察者已看到垂直位移。重设观测原点，让后续步行重新证明远端目标确实在动。
	_observed = Vector3.INF
	_moved = false
	_report({"event": "jump", "realm": avatar.realm_idx, "hero": avatar.hero_id, "light": avatar.is_light_mode(),
		"rise": top - start, "air": lifted,
		"landed": avatar.st == Player.St.GROUND and avatar.is_on_floor(), "maxCorrection": correction})


# 涩谷换版后旧坐标已经没有陶罐。只从本人本轮已收到的搜点选择，按键走向实物，不发指定点号或完成消息。
func _sample_search() -> void:
	var avatar := _main.get("player") as Player
	var camera := _main.get("cam") as CameraRig
	var level: Node = _main.get("level")
	var view: Node = level.get("_raid_view")
	var start := Time.get_ticks_msec()
	var origin := Vector2(avatar.global_position.x, avatar.global_position.z)
	var site := ""
	var spot := Vector2.ZERO
	var done := false
	var dropped := false
	var base := (view.get("bag") as Array).size()
	var initial := {}
	for item: Dictionary in view.get("bag"):
		if item.has("uid"):
			initial[item.uid] = true
	var gear := []
	while Time.get_ticks_msec() - start < 18000:
		await get_tree().process_frame
		var entries: Dictionary = view.get("entries")
		if site.is_empty():
			var dist := INF
			for key: String in entries:
				var entry: Dictionary = entries[key]
				if not key.begins_with("site:") or entry.data.has("readyAt") or entry.data.kind not in ["jar", "urn"]:
					continue
				var point := Vector2(entry.x, entry.z)
				if origin.distance_squared_to(point) < dist:
					dist = origin.distance_squared_to(point)
					site = key
					spot = point
			if site.is_empty():
				continue
		# 行走中不更换任务目标。冷却与这份投影的掉落必须同时出现，并取得本来不在行囊里的装备。
		if entries.has(site) and entries[site].data.has("readyAt"):
			done = true
		var target := spot
		var here := Vector2(avatar.global_position.x, avatar.global_position.z)
		var best := INF
		if done:
			for key: String in entries:
				if not key.begins_with("drop:"):
					continue
				var row: Dictionary = entries[key]
				var point := Vector2(row.x, row.z)
				if point.distance_to(spot) < 10.0 and point.distance_squared_to(here) < best:
					target = point
					best = point.distance_squared_to(here)
					dropped = true
			for item: Dictionary in view.get("bag"):
				if item.has("uid") and not initial.has(item.uid) and not gear.has(item.uid):
					gear.append(item.uid)
		if dropped and not gear.is_empty() and (view.get("bag") as Array).size() > base:
			break
		var move := target - here
		if move.length() > 0.85:
			camera.yaw = atan2(-move.x, -move.y)
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
	Input.action_release("move_forward")
	_report({"event": "searched", "siteDone": done, "dropped": dropped, "pos": str(avatar.global_position),
		"site": site, "point": [spot.x, spot.y], "gear": gear,
		"actors": (_main.get("_room_actors").get("_nodes") as Dictionary).size(),
		"items": (view.get("bag") as Array).size() - base})


# 从真实账号门面提交完整十槽配置，避免用单元素测试档绕过备战页的空槽约束。
func _prepare_spell(id: String) -> void:
	# 把领取、换武器和配置完成分开记时，定位双浏览器联验时首条指令等待在哪一步。
	var began := Time.get_ticks_msec()
	_report({"event": "equip-phase", "id": id, "phase": "begin", "elapsed": 0})
	var actions := Profile.remote_actions()
	if Profile.weapon() != "fajue" and not actions.select_weapon("fajue"):
		_report({"event": "error", "message": "切换法诀失败"})
		return
	var end := Time.get_ticks_msec() + 6000
	while actions.busy() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_report({"event": "equip-phase", "id": id, "phase": "weapon", "elapsed": Time.get_ticks_msec() - began})
	var chain := [id, "", "", "", "", "", "", "", "", ""]
	if not actions.configure_fajue(chain, []):
		_report({"event": "error", "message": "提交诀位失败"})
		return
	while actions.busy() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	_report({"event": "equipped", "id": id, "elapsed": Time.get_ticks_msec() - began,
		"ok": Profile.weapon() == "fajue" and Profile.remote_fajue().get("chain") == chain})


# 无头浏览器有时只更新按键状态而不投递视口事件。通过观察实际分发，保证每次按下和抬起都只交给视口一次。
var _observing_key: Key = KEY_NONE
var _key_delivered := false
var _combo_at := -1
var _combo_clicks := []


func _input(event: InputEvent) -> void:
	# 网页只记录已经锁住光标的左键按下，不把请求捕获的第一次点击算成攻击。
	if _combo_at >= 0 and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_combo_clicks.append(Time.get_ticks_msec() - _combo_at)
	if _observing_key != KEY_NONE and event is InputEventKey and event.physical_keycode == _observing_key:
		_key_delivered = true


# 按键必须经过视口、场景焦点和正式输入门，记录本人同一技能的房间回执。
# X 只发变身意图，必须等房间下发本人状态，不能直接调用角色的单机变身入口。
# 断桥先用真实重力落到旧桥面以下，单独核对通用飞行未开放，再由技能预留入口脱离。
func _sample_gap(yaw: float) -> void:
	var hero := _main.get("player") as Player
	var camera := _main.get("cam") as CameraRig
	# 断口原先只报高度，无法区分正常起飞和回拉后的起飞，沿用四图飞行的逐帧校正口径。
	var motion: RefCounted = _main.get("_room_motion")
	var previous: Vector3 = motion.get("_applied")
	var last := Time.get_ticks_usec()
	var frames: Array[float] = []
	var corrected := 0
	var maximum := 0.0
	var now: int
	var applied: Vector3
	var start := hero.global_position
	var low := start.y
	var pitch := camera.pitch
	var grounded := hero.is_on_floor()
	camera.yaw = yaw
	Input.action_press("move_forward")
	var end := Time.get_ticks_msec() + 2600
	while Time.get_ticks_msec() < end and low > start.y - 4.0:
		await get_tree().physics_frame
		now = Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		applied = motion.get("_applied")
		if applied != previous:
			corrected += 1
			maximum = maxf(maximum, applied.distance_to(previous))
		previous = applied
		camera.yaw = yaw
		low = minf(low, hero.global_position.y)
	Input.action_release("move_forward")
	camera.pitch = CameraRig.PITCH_MAX
	var fly := InputEventAction.new()
	fly.action = "fly"
	fly.pressed = true
	Input.parse_input_event(fly)
	await get_tree().physics_frame
	now = Time.get_ticks_usec()
	frames.append((now - last) / 1000.0)
	last = now
	applied = motion.get("_applied")
	if applied != previous:
		corrected += 1
		maximum = maxf(maximum, applied.distance_to(previous))
	previous = applied
	fly.pressed = false
	Input.parse_input_event(fly)
	# 12 月 17 日已移除通用飞行按键。保留负例后只触发一次既有入口，仍走起飞耗蓝、受控和房间校验。
	# 与四图飞行自检口径一致，不模拟已上线的技能，也不直接改状态或高度。
	var key_blocked := hero.st != Player.St.FLY and hero.st != Player.St.TAKEOFF
	if key_blocked and low < start.y - 1.0:
		hero.toggle_flight()
	var started := hero.st == Player.St.FLY or hero.st == Player.St.TAKEOFF
	Input.action_press("move_forward")
	var high := hero.global_position.y
	end = Time.get_ticks_msec() + 1450
	while Time.get_ticks_msec() < end and high < start.y + 12.0:
		await get_tree().physics_frame
		now = Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		applied = motion.get("_applied")
		if applied != previous:
			corrected += 1
			maximum = maxf(maximum, applied.distance_to(previous))
		previous = applied
		camera.pitch = CameraRig.PITCH_MAX
		high = maxf(high, hero.global_position.y)
	Input.action_release("move_forward")
	camera.pitch = pitch
	frames.sort()
	_report({"event": "gap", "keyBlocked": key_blocked, "started": started, "correctedFrames": corrected, "maxCorrection": maximum, "p95": frames[int(frames.size() * 0.95)], "grounded": grounded, "start": [start.x, start.y, start.z], "low": low, "high": high, "mode": int(hero.st)})
	if hero.st == Player.St.FLY:
		hero.toggle_flight()


# 从正式布局读出升、疾游，摇杆用独立触点。缺按钮时直接失败，不能借键盘代按。
func _ride_touch(points: Array[Vector2], down: bool) -> void:
	for i in points.size():
		var tap := InputEventScreenTouch.new()
		tap.index = i + 3
		tap.position = points[i]
		tap.pressed = down
		get_tree().root.push_input(tap, true)
	if down:
		var drag := InputEventScreenDrag.new()
		drag.index = 3
		drag.relative = Vector2(84, -84)
		drag.position = points[0] + drag.relative
		get_tree().root.push_input(drag, true)


# 本人强制位移与旁观模型可能各自漏恢复，必须分两台客户端取样，不能用服务端位置代替。
func _sample_ride(move: bool) -> void:
	var sync: RefCounted = _main.get("_room_combat")
	var hero := _main.get("player") as Player
	var view: RefCounted = _main.get("_room_ride_view")
	var start := hero.global_position
	if move and sync.get("ride") == "ready" and hero.room_forced and _main.call("_room_combat_allowed"):
		var points: Array[Vector2] = []
		if OS.get_cmdline_user_args().has("--touch"):
			var pad := _main.get("touch") as Node
			var size: Vector2 = pad.call("_size")
			points.append(size * Vector2(0.21, 0.7))
			for info: Dictionary in pad.get_script().get_script_constant_map().get("BUTTONS", []):
				if info.id in ["move", "dash"] and pad.call("_btn_on", info):
					points.append(pad.call("_btn_pos", info))
			if points.size() != 3:
				_report({"event": "ride", "error": "缺少升或疾游按钮"})
				return
			_ride_touch(points, true)
		elif _tower and start.x < -480.0:
			# 保持初始朝向到上座，验证图外准星未收龙。再朝图内掉头，先留足旋转时间才加速。
			var rig := _main.get("cam") as CameraRig
			rig.yaw = atan2(start.x, start.z)
			rig.pitch = 0.0
			Input.action_press("move_forward")
			Input.action_press("jump")
			await get_tree().create_timer(1.65).timeout
			Input.action_press("sprint")
		else:
			for key in ["move_forward", "move_right", "jump", "sprint"]:
				Input.action_press(key)
		await get_tree().create_timer(1.1).timeout
		if not points.is_empty():
			# 触控驭龙不应触发普通起跳和疾跑，按主场景同一组独立动作核对按下与释放。
			var controls := _main.get("touch") as Node
			var pressed: bool = controls.call("ride_held", "ride_up") and controls.call("ride_held", "ride_dash") and Input.is_action_pressed("move_forward")
			_ride_touch(points, false)
			if not pressed or controls.call("ride_held", "ride_up") or controls.call("ride_held", "ride_dash") or Input.is_action_pressed("move_forward"):
				_report({"event": "ride", "error": "驭龙摇杆或升和疾游按下释放异常"})
				return
		else:
			for key in ["move_forward", "move_right", "jump", "sprint"]:
				Input.action_release(key)
		await get_tree().create_timer(0.3).timeout
	_report({"event": "ride", "meter": _meter_sample(), "phase": sync.get("ride"), "forced": hero.room_forced,
		"local": view.get("_self") != null, "others": view.get("_live").size(),
		"distance": hero.global_position.distance_to(start), "rise": hero.global_position.y - start.y,
		"allowed": _main.call("_room_combat_allowed")})


# 把镜头对准隔离房修士后只按前进与冲刺。授权出现、加速和松手退出都由正式逻辑决定。
func _sample_wind() -> void:
	var hero := _main.get("player") as Player
	var camera := _main.get("cam") as CameraRig
	var start := hero.global_position
	var end := Time.get_ticks_msec() + 1750
	var peak := 0.0
	var seen := false
	var shift := InputEventAction.new()
	shift.action = "sprint"
	shift.pressed = true
	camera.yaw = PI * 0.5
	camera.pitch = 0.0
	Input.action_press("move_forward")
	Input.parse_input_event(shift)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		camera.yaw = PI * 0.5
		camera.pitch = 0.0
		if hero.room_wind.is_finite():
			seen = true
			peak = maxf(peak, -hero.velocity.x)
		if start.x - hero.global_position.x > 25.0:
			break
	Input.action_release("move_forward")
	var stop := InputEventAction.new()
	stop.action = "sprint"
	stop.pressed = false
	Input.parse_input_event(stop)
	await get_tree().create_timer(0.4).timeout
	_report({"event": "wind", "seen": seen, "peak": peak, "distance": start.x - hero.global_position.x,
		"released": not hero.sprinting() and not hero.room_wind.is_finite(), "state": int(hero.st)})


# 只在本席首次收到可闪提示时点按一次，等落脚真实改变后再按 J，不直接改姿态或强制位移。
func _sample_counter() -> void:
	var hero := _main.get("player") as Player
	var sync: RefCounted = _main.get("_room_combat")
	var start := hero.global_position
	var end := Time.get_ticks_msec() + 3500
	var seen := false
	var moved := false
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		if not seen and sync.get("flash_ready"):
			seen = true
			# 模拟实体 Shift 按下一帧再释放，记录发键时本人看到的步与客户端受理情况。
			for down: bool in [true, false]:
				var shift := InputEventKey.new()
				shift.physical_keycode = KEY_SHIFT
				shift.keycode = KEY_SHIFT
				shift.pressed = down
				get_tree().root.push_input(shift, true)
				_report({"event": "flash-key", "down": down, "state": int(hero.st), "used": hero.get("_shift_used"),
					"allowed": _main.call("_room_combat_allowed"), "forced": hero.room_forced, "can": sync.get("flash_ready"),
					"phase": sync.get("phase"), "tick": sync.get("render_tick"), "latest": sync.get("_latest")})
				if down:
					await get_tree().process_frame
		if seen and Vector2(hero.global_position.x - start.x, hero.global_position.z - start.z).length() > 1.7 and not hero.room_forced:
			moved = true
			for down: bool in [true, false]:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_J
				key.keycode = KEY_J
				key.pressed = down
				get_tree().root.push_input(key, true)
			break
	_report({"event": "counter", "seen": seen, "moved": moved, "distance": hero.global_position.distance_to(start)})


# 首拳后不抢按。只在本人真实对拼提示和强制位移同时成立时连续敲 J，提示消失立即停。
func _sample_brawl() -> void:
	var hero := _main.get("player") as Player
	var view: Node = _main.get("level").get("_raid_view")
	var end := Time.get_ticks_msec() + 6200
	var count := 0
	var shown := false
	var done := false
	var next := 0
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		var active := int(view.get("_duel_id")) >= 40 and hero.room_forced
		if shown and not active:
			done = true
			break
		shown = shown or active
		if (count == 0 or active) and Time.get_ticks_msec() >= next:
			next = Time.get_ticks_msec() + 82
			for down: bool in [true, false]:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_J
				key.keycode = KEY_J
				key.pressed = down
				# 只在最初几次对拼按下时记录层级，区分姿态拒绝、出生号不一致和上行未抵达。
				if active and down and count in [1, 3, 6]:
					var sync: RefCounted = _main.get("_room_combat")
					var force: int = _main.get("_room_motion").get("_force_start")
					var can: bool = view.call("brawl_input", key, _main.get("_room_round"), sync, force, false, false)
					_report({"event": "tap-state", "can": can, "force": force, "duel": view.get("_duel_start"),
						"state": int(hero.st), "ready": _main.call("_room_input_ready"), "phase": sync.get("phase"),
						"match": sync.call("matches_birth", view.get("_duel_id"), view.get("_duel_birth"))})
				get_tree().root.push_input(key, true)
			count += 1
	_report({"event": "brawl", "count": count, "shown": shown, "done": done})


# 核对 HUD 和触控消费的只读对象。只采本人可见的时间、四槽冷却和龙息，不导出账号数据。
func _meter_sample() -> Dictionary:
	var meter: RefCounted = _main.get("_room_combat").get("inherit_view")
	var controls := _main.get("touch") as Node
	var bars := []
	for i in 4:
		var slot: Dictionary = meter.call("skill_info", i)
		bars.append(slot.get("left", -1))
	return {"id": meter.get("id"), "active": meter.get("active"), "time": meter.get("fruit_t"),
		"slots": bars, "fuel": meter.get("attack_ticks"), "hud": _main.get("hud").get("room_meter") == meter,
		"touch": controls == null or controls.get("room_meter") == meter}


func _sample_form(activate: bool) -> void:
	var sync: RefCounted = _main.get("_room_combat")
	var end := Time.get_ticks_msec() + 4500
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		if sync.get("has_transform") and _main.call("_room_combat_allowed") and sync.get("render_tick") == sync.get("_latest"):
			break
	var before := str(sync.get("active_inherit"))
	if activate:
		for down: bool in [true, false]:
			var key := InputEventKey.new()
			key.physical_keycode = KEY_X
			key.keycode = KEY_X
			key.pressed = down
			get_tree().root.push_input(key, true)
		while sync.get("active_inherit") == "" and Time.get_ticks_msec() < end:
			await get_tree().process_frame
	_report({"event": "form", "meter": _meter_sample(), "before": before, "active": sync.get("active_inherit"),
		"bound": Profile.remote_inherit().get("bound"), "capable": sync.get("has_transform"), "result": sync.get("result")})


# 连段按真实时间输入，不能等每个回执才按下一次，否则测不到提前接段和网络延迟。
# 先打一拳起头，第二下按住方向再点，走真实的摇杆派生。
func _sample_branch(action: StringName) -> void:
	var combat: RefCounted = _main.get("_room_combat")
	var seen := []
	var collect := func(event: Dictionary) -> void:
		if int(event.get("kind", 0)) in [4, 5] and int(event.id) == int(combat.get("self_id")):
			seen.append(event.duplicate())
	combat.connect("notice", collect)
	# 原版第一拳不接方向，从第二拳起才派生。
	for n in 3:
		if n > 0:
			await get_tree().create_timer(0.34).timeout
			if n == 2:
				Input.action_press(action)
			await get_tree().process_frame
		for down in [true, false]:
			var press := InputEventKey.new()
			press.keycode = KEY_J
			press.physical_keycode = KEY_J
			press.pressed = down
			get_tree().root.push_input(press, true)
			await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	Input.action_release(action)
	await get_tree().create_timer(1.1).timeout
	combat.disconnect("notice", collect)
	_report({"event": "branch", "strikes": seen, "weapon": Profile.weapon()})


func _sample_combo(mouse: bool, taps := 4) -> void:
	var combat: RefCounted = _main.get("_room_combat")
	if mouse:
		# 浏览器只有在真实用户手势内才允许捕获，先点击画布，收到确认后再发四次左键。
		_report({"event": "combo-focus", "locked": Input.mouse_mode == Input.MOUSE_MODE_CAPTURED})
		var limit := Time.get_ticks_msec() + 3500
		while Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and Time.get_ticks_msec() < limit:
			await get_tree().process_frame
		await get_tree().create_timer(0.5).timeout
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var strikes := []
	var collect := func(event: Dictionary) -> void:
		if int(event.get("kind", 0)) == 4 and int(event.id) == int(combat.get("self_id")):
			strikes.append(event.duplicate())
	combat.connect("notice", collect)
	var started := Time.get_ticks_msec()
	var presses := []
	# 一下点按真正按住了多少毫秒。进图后首帧可能卡顿，卡得久就真的成了长按。
	var holds := []
	if mouse:
		_combo_clicks.clear()
		_combo_at = started
		_report({"event": "combo-ready", "locked": captured})
		while _combo_clicks.size() < 4 and Time.get_ticks_msec() - started < 3500:
			await get_tree().process_frame
		_combo_at = -1
		presses.assign(_combo_clicks)
	else:
		for hit in taps:
			while Time.get_ticks_msec() - started < hit * 365:
				await get_tree().process_frame
			presses.append(Time.get_ticks_msec() - started)
			var pressed_at := Time.get_ticks_msec()
			for down in [true, false]:
				if not down:
					holds.append(Time.get_ticks_msec() - pressed_at)
				var press := InputEventKey.new()
				press.keycode = KEY_J
				press.physical_keycode = KEY_J
				press.pressed = down
				get_tree().root.push_input(press, true)
				await get_tree().process_frame
	await get_tree().create_timer(1.6).timeout
	combat.disconnect("notice", collect)
	_report({"event": "combo", "mouse": mouse, "captured": captured, "presses": presses, "holds": holds,
		"strikes": strikes, "weapon": Profile.weapon(), "active": _main.get("_room_awake")})


func _sample_cast(kind: String) -> void:
	var sync: RefCounted = _main.get("_room_combat")
	# 普攻、觉醒和收尾走实际按键，让服务端按当前武器与状态选招。
	# 两种剑形态沿用相同的键，不能按预期技能编号伪造觉醒成功。
	var button: Key = {"skill-z": KEY_Z, "blade-q": KEY_Q, "blade-r": KEY_R, "jab": KEY_J, "awaken": KEY_V, "finale": KEY_R, "dragon": KEY_H, "volt": KEY_E, "quake": KEY_R, "spell": KEY_J, "heat": KEY_E, "breath": KEY_Q, "qi": KEY_E}[kind]
	var continuous := kind in ["heat", "breath", "qi"]
	# 等到已展示同步步再模拟按键，避免把切图黑幕期间的输入算成战斗失败。
	var ready_at := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < ready_at:
		await get_tree().process_frame
		if _main.call("_room_combat_allowed") and sync.get("render_tick") == sync.get("_latest") and int(sync.get("render_tick")) > 0:
			break
	var seen := []
	var collect := func(event: Dictionary) -> void:
		if int(event.get("kind", 0)) == 4 and int(event.id) == int(sync.get("self_id")):
			seen.append(event)
	sync.connect("notice", collect)
	# 按实际布局中心落指，同时验证输入门和按键可见性；未显示的按钮不得用键盘兜底。
	# 以实际按键映射查四个触屏槽，防止隐藏按钮或漏映射时键盘替代使测试误过。
	var pad_slots := {KEY_J: "attack", KEY_V: "awk", KEY_E: "shot", KEY_Z: "art", KEY_Q: "summon", KEY_R: "ult"}
	var finger_mode := OS.get_cmdline_user_args().has("--touch") and pad_slots.has(button)
	var center := Vector2.ZERO
	if finger_mode:
		var pad := _main.get("touch") as Node
		var target_button: String = pad_slots[button]
		var buttons: Array = pad.get_script().get_script_constant_map().get("BUTTONS", [])
		for info: Dictionary in buttons:
			if info.id == target_button and pad.call("_btn_on", info):
				center = pad.call("_btn_pos", info)
		if center == Vector2.ZERO:
			sync.disconnect("notice", collect)
			_report({"event": "error", "message": "触屏按钮不可用 " + target_button})
			return
	for down: bool in [true, false]:
		if finger_mode:
			var finger := InputEventScreenTouch.new()
			finger.index = 2
			finger.pressed = down
			finger.position = center
			get_tree().root.push_input(finger, true)
			Input.flush_buffered_events()
			await get_tree().process_frame
			if down and continuous:
				await get_tree().create_timer(0.95).timeout
			continue
		var key := InputEventKey.new()
		key.physical_keycode = button
		key.keycode = button
		key.pressed = down
		if continuous:
			# 持续技每帧读物理键，单独推给视口会导致下一帧自动松手。让真实输入系统维护按住状态。
			_observing_key = button
			_key_delivered = false
			key.window_id = get_window().get_window_id()
			Input.parse_input_event(key)
			Input.flush_buffered_events()
			if not _key_delivered:
				get_tree().root.push_input(key, true)
			_observing_key = KEY_NONE
			_report({"event": "key-state", "key": kind, "down": down, "delivered": _key_delivered,
				"held": Input.is_physical_key_pressed(button), "phase": sync.get("phase")})
			if down:
				await get_tree().create_timer(0.95).timeout
		else:
			get_tree().root.push_input(key, true)
		if down and kind == "dragon":
			await get_tree().create_timer(0.35).timeout
	var end := Time.get_ticks_msec() + 3000
	while (seen.is_empty() or (continuous and sync.get("result") == "")) and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	sync.disconnect("notice", collect)
	# 再次按下剑气时既要看到新回执，也要看到客户端已画出的剑气数增加。
	_report({"event": "cast", "waves": _main.get("_room_qi_n") if kind == "qi" else 0, "kind": kind, "touch": finger_mode, "receipt": seen.front() if not seen.is_empty() else {},
		"weapon": Profile.weapon(), "chain": Profile.remote_fajue().get("chain"), "shown": sync.get("render_tick"),
		"result": sync.get("result"), "phase": sync.get("phase"), "allowed": _main.call("_room_combat_allowed")})


func _lo_book() -> Dictionary:
	return {"stash": Profile.stash().size(), "garage": Profile._field("garage", []), "cap": Profile.stash_cap(),
			"credits": Profile.lingshi(), "orders": (Profile._field("weekly", [0, 0, 0, 0]) as Array)[3],
			"bound": InheritStore.bound_id_raw(), "count": InheritStore.cnt(RELIC)}


func _lo_idle(page: Loadout) -> bool:
	var end := Time.get_ticks_msec() + 12000
	while page.pane() == null or page.trade.busy() or Profile.remote_actions().busy():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true


## 真服上把新的花钱操作各走一遍：买车、扩仓库、重校、定制，最后在养成页换本命。每笔都要等确认才变，写的钱就是账上的差
func _check_spend(page: Loadout, notes: Array[String]) -> String:
	if not await _lo_idle(page) or page.tab_key() != "hub" or Profile.stash().size() != 1:
		return "备战未就绪"
	var uid: String = Profile.stash()[0].uid
	var set_id: String = Loadout.Data.Gear.D.SETS.keys()[0]
	var got: Array[Dictionary] = []
	var trade := func(op: String, args: Array) -> bool:
		return page.trade.run(op, args, func(r: Dictionary) -> void: got.append(r)) == ""
	var steps := [
		["买车", func() -> bool: return Own.buy("meteor") == "", func() -> bool: return Own.owned("meteor")],
		["扩仓库", trade.bind("upgrade_stash", []), func() -> bool: return Profile.stash_cap() == 70],
		["重校", trade.bind("recal", [uid, 0]), func() -> bool: return (Profile.stash()[0].get("recal", {}) as Dictionary).has("o")],
		["保留原词条", trade.bind("recal_choose", [uid, false]), func() -> bool: return not (Profile.stash()[0].get("recal", {"o": 0}) as Dictionary).has("o")],
		["定制", trade.bind("order_gear", ["badge", set_id]), func() -> bool: return Profile.stash().size() == 2],
	]
	var before: Dictionary
	for step: Array in steps:
		before = _lo_book()
		got.clear()
		if not (step[1] as Callable).call() or not Profile.remote_actions().busy() or _lo_book() != before:
			return "%s提交前后" % step[0]
		if not await _lo_idle(page) or not (step[2] as Callable).call():
			return "%s回执 %s" % [step[0], got.map(func(r: Dictionary) -> String: return str(r.code))]
		if step[0] != "买车" and (got.size() != 1 or not got[0].ok or int(got[0].credits) != Profile.lingshi() - int(before.credits)):
			return "%s回执写的钱 %s" % [step[0], got]
		notes.append(step[0])
	# 已经有的车不能再买
	if Own.buy("meteor") == "" or Profile.remote_actions().busy():
		return "重复买车"
	page._set_tab("grow:" + RELIC)
	await get_tree().create_timer(1.0).timeout
	if not await _lo_idle(page) or page.tab_key() != "grow" or str(page.pane().get("id")) != RELIC:
		return "传承未就绪"
	before = _lo_book()
	page.tap("bind")
	var ask := page.modal()
	if ask == null or Profile.remote_actions().busy() or str(ask.call("why")) != "":
		return "替换确认前"
	ask.call("confirm")
	if not Profile.remote_actions().busy() or str(ask.get("st")) != "wait" or _lo_book() != before:
		return "替换确认"
	if not await _lo_idle(page) or str(ask.get("st")) != "done" or not bool((ask.get("receipt") as Dictionary).ok) or str(page.get("_msg")) != "":
		return "传承回执"
	notes.append(str((ask.get("receipt") as Dictionary).note))
	return ""


# 只数已经挂进场景且能显示的木偶与名牌，数据包有名字并不能证明游戏里看得见。
func _aid_view(level: Node) -> Dictionary:
	var actors: Node = _main.get("_room_actors")
	var people: Dictionary = _main.get("_room_people")
	var puppets: Dictionary = actors.get("_nodes")
	var tip: Label = level.get("_raid_view").get("_tip")
	var badges := []
	var peer := ""
	var targetable := 0
	for id: int in people:
		var tag: Label3D = people[id]
		if id < 40 and tag.is_visible_in_tree():
			peer = tag.text
		var puppet: Node3D = puppets.get(id)
		if not is_instance_valid(puppet) or not puppet.is_visible_in_tree():
			continue
		for child: Node in puppet.get_children():
			if child is Label3D and child.is_visible_in_tree() and child.text.begins_with("助战 · "):
				badges.append(child.text)
				if tag.is_visible_in_tree():
					targetable += 1
	# 读到非空字符串还不够，必须与真正的屏幕范围核对。
	var in_view := tip.is_visible_in_tree() and get_viewport().get_visible_rect().encloses(tip.get_global_rect())
	in_view = in_view and tip.get_theme_font("font") == _main.get("font")
	return {"event": "aid-view", "tip": tip.text if in_view else "",
			"peer": peer, "badges": badges, "targetable": targetable}

# 两端和单机共用按键序列。记录系统时间用于同机对齐，延迟用单调时钟计算。
var _inherit_started := false


func _inherit_key(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.window_id = get_window().get_window_id()
	key.pressed = down
	_observing_key = code
	_key_delivered = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	if not _key_delivered:
		get_tree().root.push_input(key, true)
	_observing_key = KEY_NONE


func _inherit_climb() -> void:
	# 天罗贴地不足八十厘米自动松丝，先仰头前飞，给完整摆动留出净空。
	var rig := _main.get("cam") as CameraRig
	rig.yaw = 0.0
	rig.pitch = CameraRig.PITCH_MAX
	_inherit_key(KEY_W, true)
	await get_tree().create_timer(1.35).timeout
	_inherit_key(KEY_W, false)
	rig.pitch = CameraRig.PITCH_DEFAULT
	await get_tree().create_timer(0.65).timeout
	_report({"event": "kit-height", "y": (_main.get("player") as Player).global_position.y})


# 只在独立临时档进试剑台，避免单机对照污染房间或日常存档。
func _inherit_solo() -> void:
	await get_tree().create_timer(1.1).timeout
	Profile.set_cult(90, 0.0)
	await _main.call("_goto_test_hall")
	var p := _main.get("player") as Player
	p.set_hero("yujian")
	p.set_realm(3, false)
	await get_tree().create_timer(0.5).timeout
	# 试剑台默认朝右，玄铁在蓄势首帧按身体定向，须先与涩谷的前向对齐才能测右转。
	(_main.get("cam") as CameraRig).yaw = 0.0
	p.face_now(0.0)
	p.enter_air_combat()
	await get_tree().create_timer(0.85).timeout
	if InheritStore.bound_id() == "tianluo_yinsi":
		await _inherit_climb()
	_inherit_key(KEY_X, true)
	_inherit_key(KEY_X, false)
	await get_tree().create_timer(0.32).timeout
	print("PF19 SOLO ", p.fruit.get("cur_id"), " ", p.fruit.get("active"), " ", p.st)
	if not p.fruit.get("active"):
		get_tree().quit(2)
		return
	# 定时器在玩家处理完本帧后回调，等下一帧再按，防止跳键边沿在玩家读取之前过期。
	await get_tree().process_frame
	await _inherit_play(JSON.parse_string(OS.get_environment("PF59B19_SOLO")), true)
	get_tree().quit()


# 山跃落地高度不能证明着地震已发，另记两端真正收到的画面编号。
func _inherit_show(kind: String, header: Dictionary, _positions: PackedFloat32Array) -> void:
	if kind == "game:show" and header.get("rows") is Array and int(header.recoveryId) == int(_main.get("_room_round")):
		_report({"event": "kit-show", "t": Time.get_unix_time_from_system() * 1000.0, "fx": header.rows})


# 两端各自记录正式回执，便于与房间扣血账区分，避免把一次广播算成两次命中。
func _inherit_notice(event: Dictionary) -> void:
	if int(event.kind) in [4, 5, 6, 7]:
		_report({"event": "kit-notice", "t": Time.get_unix_time_from_system() * 1000.0, "data": event})


func _inherit_play(plan: Dictionary, solo := false) -> void:
	if plan.has("pf20") and not solo:
		var source: RefCounted = _main.get("_room_combat")
		if not source.is_connected("notice", _inherit_notice):
			source.connect("notice", _inherit_notice)
	if not solo and not _watched.is_connected("received", _inherit_show):
		_watched.connect("received", _inherit_show)
	var p := _main.get("player") as Player
	var peer := int(plan.get("peer", -1))
	var keys := {"W": KEY_W, "D": KEY_D, "A": KEY_A, "Q": KEY_Q, "Z": KEY_Z, "JUMP": KEY_SPACE, "SHIFT": KEY_SHIFT}
	# Q、Z 不接受上一显示步。与正式变身探针一样等到可出招帧，防止信箱恰在收包和显示之间到达。
	if peer < 0 and not solo and plan.run == "move":
		var combat: RefCounted = _main.get("_room_combat")
		var deadline := Time.get_ticks_msec() + 1200
		while Time.get_ticks_msec() < deadline:
			if _main.call("_room_combat_allowed") and combat.get("render_tick") == combat.get("_latest") and int(combat.get("render_tick")) >= 0:
				break
			await get_tree().process_frame
	# 觉醒走与实机相同的键盘按下和释放，不能直接调用技能。
	keys["V"] = KEY_V
	var events: Array = plan.keys_list
	var i := 0
	var cam := _main.get("cam") as CameraRig
	if peer < 0:
		# 单机玄铁从空战朝向取首帧，单改相机不会更新该值。
		if solo and p.fruit.get("cur_id") == "xuantie_benleiquan":
			p.air.face_yaw = 0.0
		cam.yaw = 0.0
		cam.pitch = CameraRig.PITCH_DEFAULT
	var start := Time.get_ticks_usec()
	var wall := Time.get_unix_time_from_system() * 1000.0
	while true:
		var ms := (Time.get_ticks_usec() - start) * 0.001
		var row := {"event": "kit", "t": wall + ms, "ms": ms, "run": plan.run}
		var point := p.global_position
		if peer >= 0:
			# 隐身只藏外形。父节点仍插值，不能拿父节点可见性当成外形。
			var actors := _main.get("_room_actors") as Node
			var body := actors.get("_nodes").get(peer) as Node3D if is_instance_valid(actors) else null
			var tag := _main.get("_room_people").get(peer) as Label3D
			if is_instance_valid(body):
				row.distance = point.distance_to(body.global_position)
				point = body.global_position
				row.visible = body.get("visual").is_visible_in_tree()
				row.tag = is_instance_valid(tag) and tag.is_visible_in_tree()
				row.far = body.get("_st_far")
			else:
				row.missing = true
		else:
			row.drive = p.kit_drv if solo else p.room_forced
			row.air = p.st == Player.St.AIR
			row.pace = p.room_pace
			# 拔根不应消耗普通闪现，记录次数与位置以区分闪键被重复处理。
			row.dash = p.dash_n
			# 入口按人物中心算，保留实际门状态，区分自动穿过、按闪和本机普通瞬身。
			if plan.has("pf20"):
				row.cd = p.get("_blink_cd")
				row.left = p.get("_dash_left")
				row.gates = []
				for door: Node in get_tree().get_nodes_in_group("xs21_rift"):
					if door is Node3D:
						var at := (door as Node3D).global_position
						row.gates.append([door.get("role"), door.call("is_open"), p.center().distance_to(at), at.x, at.y, at.z])
				if not solo:
					row.rift = _main.get("_room_rift")
					row.flash = _main.get("_room_combat").get("flash_seq")
			if solo:
				row.form = p.fruit.get("cur_id") if p.fruit.get("active") else ""
				if row.form == "tayun_bu":
					row.step = p.kit.get("stat").get("step", 0)
					row.cloud = p.kit.get("stat").get("cloud_land", 0)
				if row.form == "zhenyue_shanyin":
					row.quake = p.kit.get("stat").get("land_quake", 0)
			else:
				var sync: RefCounted = _main.get("_room_combat")
				row.form = sync.get("active_inherit")
				row.result = sync.get("result")
				row.phase = sync.get("phase")
				row.tick = sync.get("render_tick")
				row.latest = sync.get("_latest")
				row.allowed = _main.call("_room_combat_allowed")
		if not row.has("missing"):
			row.pos = [point.x, point.y, point.z]
		while i < events.size() and ms >= float(events[i][0]):
			var name_key := str(events[i][1])
			var code: Key = keys[name_key]
			_inherit_key(code, events[i][2])
			_report({"event": "kit-key", "ms": ms, "t": wall + ms, "run": plan.run, "key": name_key,
				"down": events[i][2], "held": Input.is_physical_key_pressed(code), "delivered": _key_delivered})
			i += 1
		_report(row)
		if ms >= float(plan.duration):
			break
		await get_tree().process_frame
	_report({"event": "kit-end", "run": plan.run})
