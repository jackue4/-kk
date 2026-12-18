extends Node
## 局域网联机（ENet）。一个房间 = 一局大世界，最多 40 人，随时可以中途加入。
## 结构：
##   · 房主既是服务器也是玩家；其他人按 IP 连进来。房主每秒在局域网里广播一次房间（UDP），选关界面据此列出能加入的房间。
##   · 每个人只模拟自己的主角，每秒 15 次把位置 / 朝向 / 状态 / 动作广播给所有人；别人在自己这边是一个「远程玩家」木偶（remote_player.gd）。
##   · 怪由刷出它的那个人模拟（它只追着刷出它的人打），每秒 10 次把自己名下的怪广播出去；别人那边是怪的木偶，
##     打在木偶上的伤害发回给主人结算。巢穴 Boss 谁先走近谁刷，别人看到了就不再刷自己的。
##   · 命中别的玩家：打在木偶上 → 把这一下发给对方 → 对方在自己那边按正常受击结算（能挡、能闪）。
##   · 分队：进图时选 1 / 2 / 4 人队，房主把人塞进同样人数、还有空位的队里，没有就新开一队。
##     队友之间打不到（木偶直接不吃伤害），也不会被索敌选中（队友的木偶不进索敌分组）。
##   · 表现同步：每放一柄飞剑 / 法术都发给别人，别人那边画一柄不伤人的（每人每秒最多发 40 柄，超出的不画）；
##     拳脚命中、击飞、砸地、瞬身、格挡这些打击特效按「战斗事件」转发（2026-12-10 雷劫删了，原来转发给旁观的人的劫云 / 每道雷一起删了）。
##   · 怪会追最近的玩家（不管是不是刷出它的人）：打中别人时把伤害发给那个人结算。
##   · 掉落物全房间共享：谁掉的都广播出去，拾取要向房主申请，先到先得。
##   · 玩家之间的飞剑对波：两边各自累计自己顶了多少、互相发给对方，交汇点 = 0.5 + 我顶的 − 他顶的；由发起的一方判胜负。
## 没做的：地面飞剑阵（Q）和剑诀里除飞剑以外的附带特效不同步。
## 2026-12-10 常驻世界（用户：「所有关卡常驻，没有所谓房主进去的概念，也没有一关存留多久的概念 …… 对局内的玩家随时进入退出游戏，都是在同一个关卡内」）：
##   常驻图（WORLD_MAPS：涩谷 / 旧金山）的房间不再是「某人开的一局」，而是「这张图在局域网里的世界」：
##   · 进图 = 连上局域网里同一张图的世界（main._join_world），没人在就自己撑起来；ENet 底下总要有一台当服务器，但谁撑着对玩家没有区别；
##   · 种子 / 世界时间不归撑着的人定：seed_v = 按图 id 的固定种子、room_t = 系统时钟（scripts/world/world_clock.gd），谁撑都一样；
##   · 撑着的人走了（回主城 / 关游戏 / 掉线）：房里剩下的人不出图，编号最小的那位接着撑、其他人连过去（_migrate），木偶 / 怪的木偶各自重建；
##   · 同一张图撑起了两份（两个人前后脚进了空图、换人时没找着）：只有自己一个人的那份并进别人那份（_try_merge），最后总是一份。
##   不在 WORLD_MAPS 里的（老的木兰草原自检、擂台 arena_net）照旧：房主退出则房间解散。
## 故意不写 class_name：用 preload 引用。

signal roster_changed
signal room_closed(by_host: bool)   # 2026-11-20：by_host = 房主明说关房了（收到 _closing）；false = 没打招呼就断了（多半是自己掉线）
## 2026-12-10 通用小消息（send_ext 发、各系统自己认 tag；net.gd 不解析）：from_id = 谁发的
signal ext_msg(from_id: int, tag: String, data: Array)
## 2026-12-10 常驻世界：换人撑联机 / 并房做完了（人一直在图里；木偶已清空，等别人的状态包重新建）
signal migrated

const Remote := preload("res://scripts/remote_player.gd")
const Combat := preload("res://scripts/combat.gd")
const Truce := preload("res://scripts/boss_aid/ba_truce.gd")      # 2026-12-15 BA-01 Boss 战里玩家之间休战
const World := preload("res://scripts/block_world.gd")   # 只用它的 CELL / STEP（房主在主城时记别人破开的地形）
const LOG_BLAST_MAX := 1500   # 房主在主城时最多记这么多个斗法炸坑（挨得近的并成一个）

const PORT := 24680
const DISC_PORT := 24681
## 2026-11-24 I_int：自检 / 演示模式（命令行带了别的参数，见 raid_profile.gd 的 test_mode）房间端口整体 +TEST_PORT_OFF，
## 和 arena_net.gd / lan_presence.gd 同一个做法：自动化双开测试不会进到正在玩的人的房间（记忆 lan-presence）。正式游玩 port_off = 0
const TEST_PORT_OFF := 100
const NetProfile := preload("res://scripts/raid_profile.gd")
const RoomAuth := preload("res://scripts/net_v2/auth.gd")
# 旧链只给普通编辑器和原自检。房间权限来自启动方式和账号绑定，断线或切图不能解锁局域网。
var _lan_open := false
var port_off := 0
const MAX_PLAYERS := 40
const STATE_HZ := 15.0
const MOB_HZ := 10.0
const PROJ_PER_SEC := 40.0     # 每秒最多转发这么多柄飞剑 / 法术
const NICKS := ["青云", "玄真", "凌霄", "太虚", "紫阳", "无尘", "归元", "天枢", "明月", "长风", "若水", "惊鸿"]

var active := false
var is_host := false
var my_id := 1
var my_name := ""
var team_size := 1
var players := {}        # peer id -> {name, team, size, realm}
var remotes := {}        # peer id -> Remote 木偶（只在大世界里有）
var rooms := {}          # ip -> {name, count, t}（局域网里发现的房间）
var seed_v := 0          # 这一局的种子（哪两座传送阵亮着），房主定
var cleared: Array = []  # 已经被打掉过的巢穴 Boss（区域下标）。2026-11-20 起巢穴会重生，中途加入的人不再照这个记清（只留着兼容 _welcome）
var host_run_t := 0.0    # 加入时房主那边的局内时间。2026-11-20 起局内时间各算各的，没人再用它（host / leave 时清零）
## 2026-11-20 七点之三：房间时钟——全房间共用（传送阵轮换、空间裂隙按它走）。房主建房起算，加入时拿房主的，之后各自累加、房主每 10 秒校一次。
## 和个人的局内时间（raid_manager.run_t，从自己进图算，管 20 分钟的倒计时）是两回事；房主回了主城房间还开着，这个钟也照走
var room_t := 0.0
var _clock_t := 0.0
var welcomed := false
## 2026-11-24 搜打撤 PvP 重构：房间按地图分（发现包第 4 段、握手都带地图 id）；main._enter_level 进图前设。老包不带 = 木兰草原
var map_id := "mulan"
var denied := ""         # 加入被房主拒绝的原因（地图对不上）
var raid: Node3D = null  # 大世界的玩法管理器（raid_manager.gd）；不在大世界里为 null
var player: Player

var _peer: ENetMultiplayerPeer
var _udp_in: PacketPeerUDP
var _udp_out: PacketPeerUDP
var _cast_t := 0.0
var _state_t := 0.0
var _mob_t := 0.0
var _next_team := 1
var _proj_budget := 0.0
var _claimed := {}       # 房主：已经判给别人的掉落物
var _awake_bits := {}    # 2026-11-24 F_mgr：每个人上一包的「觉醒中」位（看下降沿收觉醒描边）
var stat := {"proj": 0, "fx": 0, "mobhit": 0}   # 自检用：收到了多少别人的飞剑 / 特效 / 被别人的怪打
var pending_dug := {}            # 没人读了（2026-12-10 木兰草原删了，raid_manager 不再补地形）；只剩 RPC _welcome 还在写，等改协议时连参数一起删
var pending_drops: Array = []   # 中途加入：房主发来的、地上现有的掉落物（玩法管理器建好后取走）
var pending_blasts: Array = []  # 同 pending_dug：没人读了，只剩 _welcome 在写
## 2026-11-20 七点之二：房主回了主城、房间还开着时，房间的世界状态（破开的地形、地上的共享掉落）由这份记录接着管——
## 原来 keep_room 时从大世界拍一份（2026-12-10 keep_room 删了，_log_on 不再有人置 true），之后收到的破地形 / 掉落 / 判归属照记；中途加入的人和房主自己再入境都从这里拿
var _log_on := false
var _log_dug := {}              # 格子 → 高度上限（和 block_world 的破坏表一个格式）
var _log_blasts: Array = []     # [位置, 半径]
var _log_drops := {}            # 掉落编号 → [编号, 位置, 物品, 箱里的物品, 名字]（和 net_drop_list 一个格式）
var drop_n := 0                 # 2026-11-20：我掉的东西的编号计数，整个房间不重来（房主再入境时不会和早判过的编号撞上）
var host_closing := false       # 2026-11-20：收到了房主的关房通知（_closing）
var _quitting := false
const Proj := preload("res://scripts/spell_projectile.gd")
## 循环世界（raid_data.gd 的 LOOP）：每个人的坐标各涨各的，别人发来的位置一律先换成「离我最近的那个像」再用
const LoopData := preload("res://scripts/raid_data.gd")


static func legacy_allowed() -> bool:
	return OS.has_feature("editor") and RoomAuth.legacy_development() and not NetProfile.is_remote()


func _ready() -> void:
	# 在注册信号、转发口和玩家引用之前拦截，避免错误实例抢走房间输入。
	_lan_open = legacy_allowed()
	if not _lan_open:
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS   # 选关界面暂停着游戏时也要能发现房间
	port_off = TEST_PORT_OFF if NetProfile.test_mode() else 0
	my_name ="%s%02d" % [NICKS[randi() % NICKS.size()], randi() % 100]
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.server_disconnected.connect(_on_server_gone)
	Proj.net_sink = _on_proj
	# 2026-11-24 英雄技能（kit_canghong.gd）从主角身上找联机，发剑气的画面。
	# 2026-11-24 F_mgr（net-5）：先建的那份（主控的大世界联机）占着；擂台那份（arena_net 也跑这里）不再一建就顶掉它——
	# 谁进了世界（enter_world）谁临时接过去，离开世界时还回去（见 _meta_take / _meta_back）
	if player != null:
		var cur: Variant = player.get_meta("net") if player.has_meta("net") else null
		if cur == null or not is_instance_valid(cur):
			player.set_meta("net", self)
		# 2026-11-24 REG（F_ui 请求，combat-4 后半 / H 已知问题 4）：在主城换了英雄，房间名单里的 hero 跟着改（留着的房再入境、别人建木偶都按新的）
		if player.has_signal("hero_changed") and not player.hero_changed.is_connected(_on_hero_changed):
			player.hero_changed.connect(_on_hero_changed)
	# 2026-11-20 七点之二：关窗口 / 手机返回键走 _notification——房主先告诉房里的人「房间散了」再退（直接退的话对方只当是自己掉线）
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false


func _notification(what: int) -> void:
	# 未启用的节点不能接管关闭窗口，也不能复原别的玩家引用。
	if not _lan_open:
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_quit_after_close()
	elif what == NOTIFICATION_EXIT_TREE:
		_meta_back()      # 2026-11-24 F_mgr：这份联机要没了，主角身上的 meta 还给原来那份


func _quit_after_close() -> void:
	if _quitting:
		return
	_quitting = true
	await close_room()
	get_tree().quit()


# ---------- 局域网发现 ----------

func start_discovery() -> void:
	# 直接调用发现入口也需经过开发模式许可。
	if not _lan_open or _udp_in != null:
		return
	_udp_in = PacketPeerUDP.new()
	if _udp_in.bind(DISC_PORT + port_off) != OK:
		_udp_in = null   # 端口被占（同一台机器上开了两个）：只能手动填 IP


func stop_discovery() -> void:
	if _udp_in != null:
		_udp_in.close()
	_udp_in = null
	rooms.clear()


## 2026-11-25 主干解耦：搜打撤分支（extraction-pvp）的 RPC 表和主干不一样（主干删了 12 条 _ex_*，Godot 按方法名排序编号，混房会错位），
## 所以房间广播的标记换成主干自己的，两边的包互相看不见房间。以后再删 / 加 @rpc 方法时把后面的数字加一。
## 2026-11-30 化龙三期加了 _dhold（驭龙吞咬叼人）/ _sum_state / _sum_hit（召龙飞龙同步与受击）→ T3。
## 2026-12-10 加了通用小消息 _ext / _ext_u（涩谷 Boss 联机同步，scripts/boss_kit/bk_net.gd）→ T4。
## 2026-12-10 常驻世界（换人撑联机、固定种子、系统时钟；没增删 @rpc，但老包收到关房会被踢出图，混着连说不清）→ T5。
## 2026-12-10 渡劫删了：去掉 _trib（雷劫旁观），状态位 4（渡劫中）不再置 → T6。
const DISC_TAG := "XIUXIAN_T6"
const WorldClock := preload("res://scripts/world/world_clock.gd")
## 常驻世界的图（world_clock.gd 那一份）：撑着的人走了不散房，换人接着撑
const WORLD_MAPS := WorldClock.WORLD_MAPS
const MIGRATE_WAIT := 5.0      # 换人撑联机：等新的那位把房间撑起来、广播出来最多这么久，等不到就自己撑
const MERGE_EVERY := 3.0       # 只有自己一个人撑着时，隔这么久听一次局域网里有没有同一张图的另一份世界
var migrating := false
var _merge_t := 0.0
## main 进常驻世界的图时置 true（连世界之前）、回主城时先置 false：这期间撑着的人走了就换人撑（_migrate）——包括人还在载入、关卡没建好的时候
var world_on := false
var _world_node: Node3D = null      # 这次进的世界（enter_world 记下；leave_world 不清，换人撑完拿它重新挂上）

func _tick_discovery(dt: float) -> void:
	# 广播套接字按需创建，不能只在监听端检查。
	if not _lan_open:
		return
	if is_host and active:
		_cast_t -= dt
		if _cast_t <= 0.0:
			_cast_t = 1.0
			if _udp_out == null:
				_udp_out = PacketPeerUDP.new()
				_udp_out.set_broadcast_enabled(true)
				_udp_out.set_dest_address("255.255.255.255", DISC_PORT + port_off)
			_udp_out.put_packet(("%s|%s|%d|%s" % [DISC_TAG, my_name, players.size(), map_id]).to_utf8_buffer())
	if _udp_in != null:
		while _udp_in.get_available_packet_count() > 0:
			var s := _udp_in.get_packet().get_string_from_utf8()
			var ip := _udp_in.get_packet_ip()
			var parts := s.split("|")
			if parts.size() >= 3 and parts[0] == DISC_TAG:
				rooms[ip] = {"name": parts[1], "count": int(parts[2]), "t": 0.0, "map": parts[3] if parts.size() >= 4 else "mulan"}
		for ip: String in rooms.keys():
			rooms[ip]["t"] = float(rooms[ip]["t"]) + dt
			if float(rooms[ip]["t"]) > 3.5:
				rooms.erase(ip)


# ---------- 建房 / 加入 / 离开 ----------

func host(size: int) -> bool:
	# 旧调用者不能以开房替代 SDK 重连。
	if not _lan_open:
		return false
	leave()
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_server(PORT + port_off, MAX_PLAYERS - 1) != OK:
		_peer = null
		return false
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = true
	my_id = 1
	team_size = size
	seed_v = randi() & 0x7fffffff
	cleared.clear()
	host_run_t = 0.0      # 2026-11-20：之前加入过别人的房间也不带着旧值
	room_t = 0.0
	if WORLD_MAPS.has(map_id):
		# 2026-12-10 常驻世界：种子按图定、世界时间用系统时钟——谁撑着都一样，换人撑也不跳（world_clock.gd）
		seed_v = WorldClock.map_seed(map_id)
		room_t = WorldClock.now()
	drop_n = 0
	_claimed.clear()
	players.clear()
	_next_team = 1
	players[1] = {"name": my_name, "team": _assign_team(size), "size": size, "realm": player.realm_idx, "map": map_id, "hero": _my_hero()}
	welcomed = true
	roster_changed.emit()
	return true


## 连到 ip 上的房间；等房主回话（分队、种子）最多 timeout 秒。成功返回 true
func join(ip: String, size: int, timeout := 5.0) -> bool:
	# 未获许可时也不得先执行退房。
	if not _lan_open:
		return false
	await close_room()    # 2026-11-20：自己开着房间、里面还有人的，先打招呼再走
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(ip, PORT + port_off) != OK:
		_peer = null
		return false
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = false
	team_size = size
	welcomed = false
	denied = ""
	drop_n = 0
	var t := 0.0
	while t < timeout and not welcomed and denied == "":
		await get_tree().process_frame
		t += get_process_delta_time()
		if _peer == null or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			break
		if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and my_id == 1:
			my_id = multiplayer.get_unique_id()
			_hello.rpc_id(1, my_name, size, player.realm_idx, map_id, _my_hero())
	if not welcomed:
		leave()
	return welcomed


func leave() -> void:
	leave_world()
	if _peer != null:
		_peer.close()
	multiplayer.multiplayer_peer = null
	_peer = null
	if _udp_out != null:
		_udp_out.close()
		_udp_out = null
	active = false
	is_host = false
	welcomed = false
	host_run_t = 0.0      # 2026-11-20：离开房间清零
	room_t = 0.0
	host_closing = false
	_log_on = false
	_log_dug = {}
	_log_blasts = []
	_log_drops = {}
	my_id = 1
	players.clear()
	roster_changed.emit()


## 2026-11-20 七点之二：离开房间。我是房主、房里还有别人：先告诉大家「房间散了」（他们照撤离成功结算），等一小会儿让这句送到再真断开——
## 发完马上断的话，ENet 会把对方还没处理的这条连同断线一起丢掉，对方就分不清是房主关房还是自己掉线
func close_room() -> void:
	if active and is_host and _peer != null and players.size() > 1:
		_closing.rpc()
		await get_tree().create_timer(0.4, true, false, true).timeout
	leave()


@rpc("authority", "call_remote", "reliable")
func _closing() -> void:
	host_closing = true
	_on_server_gone.call_deferred()


## 2026-11-20：还在大世界里的人数（房主回主城看着房间时不算）
func in_world_count() -> int:
	var n := 0
	for id: int in players.keys():
		if not bool((players[id] as Dictionary).get("away", false)):
			n += 1
	return n


## 房主：给新来的人分队。1 人队各自一队；2 / 4 人队先塞进同样人数、没满的队
func _assign_team(size: int) -> int:
	if size > 1:
		var counts := {}
		for id: int in players.keys():
			var p: Dictionary = players[id]
			if int(p["size"]) == size and not bool(p.get("away", false)):   # 2026-11-20：回了主城的房主不占位
				counts[int(p["team"])] = int(counts.get(int(p["team"]), 0)) + 1
		for t: int in counts.keys():
			if int(counts[t]) < size:
				return t
	_next_team += 1
	return _next_team - 1


func my_team() -> int:
	return int(players[my_id]["team"]) if players.has(my_id) else 0


## 2026-12-15 BA-01：和他打不了 —— 同队，或者两个人里有一个在 Boss 战里 / 打完不到 10 秒（scripts/boss_aid/ba_truce.gd）
func no_pvp(id: int) -> bool:
	return is_mate(id) or Truce.blocks(id)


func is_mate(id: int) -> bool:
	return players.has(id) and players.has(my_id) and int(players[id]["team"]) == my_team()


func team_count() -> int:
	var n := 0
	for id: int in players.keys():
		# 2026-11-20：回了主城的房主不算在场的队友（AI 道友照常补位）
		if int(players[id]["team"]) == my_team() and not bool((players[id] as Dictionary).get("away", false)):
			n += 1
	return n


func _on_peer_connected(_id: int) -> void:
	pass   # 等对方发 _hello 再登记


func _on_peer_disconnected(id: int) -> void:
	if is_host and players.has(id):
		players.erase(id)
		_roster.rpc(players)
		_ex_boss_peer_gone(id)      # 2026-11-24 F_mgr：他名下的首领放掉（2026-11-25 W2b：主干只剩首领这一张表）
	_drop_remote(id)


func _on_server_gone() -> void:
	# SDK 断线由恢复轮处理，不触发旧房间散场或本地结算。
	if not _lan_open or not active:
		return      # 收到关房通知时已经处理过了
	if world_on:
		print("[world] 撑着的那位断了（%s）：关房通知=%s 关卡已建好=%s" % [map_id, host_closing, raid != null and is_instance_valid(raid)])
	if world_on and WORLD_MAPS.has(map_id) and not _quitting:
		_migrate()      # 2026-12-10 常驻世界：撑着的人走了 / 断了——人留在图里，换人接着撑
		return
	var by_host := host_closing
	leave()
	room_closed.emit(by_host)


# ---------- 2026-12-10 常驻世界：换人撑联机、并房 ----------

## 撑着的人（1 号）走了：按名单里剩下的人编号最小的那位接着撑（大家的名单一样，算出来一样），其他人在局域网里找他的房间连过去。
## 全程人留在图里：raid / 在场节点不动，只是 leave_world 再 enter_world（别人的木偶清掉、按新的状态包重建；怪的木偶 1.5 秒没包自己回收）。
## 等不到新房间（他也走了 / 局域网广播不通）就自己撑；撑重了由 _try_merge 并回去。
func _migrate() -> void:
	# 旧换主会重建整套怪物和战利品，正式房不允许这条路径。
	if not _lan_open or migrating:
		return
	migrating = true
	var old_me := my_id
	var old_host := str((players[1] as Dictionary).get("name", "")) if players.has(1) else ""
	var next := old_me
	for id: int in players.keys():
		if id != 1 and id < next:
			next = id
	var t0 := Time.get_ticks_msec()
	leave()
	var ok := false
	if next == old_me:
		ok = await _host_retry(team_size)
	else:
		ok = await _join_map(MIGRATE_WAIT, old_host)
		if not ok:
			ok = await _host_retry(team_size)
	_after_move()
	print("[world] 换人撑联机（%s）：%s，%.1f 秒；现在%s，房里 %d 人" % [map_id, "我接着撑" if next == old_me else "连到下一位",
			float(Time.get_ticks_msec() - t0) / 1000.0, ("撑着" if is_host else "连着") if active else "单机", players.size()])


## 只剩自己撑着时：局域网里有同一张图的另一份世界（人比我多，或同样一人、名字排在我前面）→ 并过去，人留在图里
func _try_merge() -> void:
	# 并房会先离开当前房间，必须在挑房前拦截。
	if not _lan_open:
		return
	var ip := _pick_room("", true)
	if ip == "" or migrating:
		return
	migrating = true
	var into := str((rooms[ip] as Dictionary).get("name", ""))
	leave()
	var ok: bool = await join(ip, team_size, 4.0)
	if not ok:
		ok = await _host_retry(team_size)
	_after_move()
	print("[world] 并房（%s）：并进 %s 的那份=%s，房里 %d 人" % [map_id, into, ok and not is_host, players.size()])


func _after_move() -> void:
	pending_drops = []      # 换房时对方发来的地面掉落：本地早有了，不再应用
	var r := _world_node
	if not world_on:
		_world_node = null
		if active:
			leave()      # 换房那几秒里人已经出图了（回主城）：别挂在别人的房间里
	elif r != null and is_instance_valid(r) and not r.is_queued_for_deletion() and active:
		enter_world(r)
	# 关卡还在载入（还没 enter_world 过）：建好时 raid_manager / world_presence 看见联机开着自己会 enter_world
	migrating = false
	_merge_t = MERGE_EVERY
	migrated.emit()


## 撑房间；端口一时还被占着（刚走的那位在同一台机器上、还没放）就隔一下再试；实在撑不起来连本机那间
func _host_retry(size: int) -> bool:
	for i in 8:
		if host(size):
			return true
		await get_tree().create_timer(0.3, true, false, true).timeout
	return await join("127.0.0.1", size, 6.0)


## 在局域网里找同一张图的房间连进去（skip_name：刚走的那位撑的旧房间，广播还没过期，跳过）；wait 秒内没找着返回 false
func _join_map(wait: float, skip_name := "") -> bool:
	# 换主后的重试和初次建连共用同一许可。
	if not _lan_open:
		return false
	start_discovery()
	var t := 0.0
	var ip := _pick_room(skip_name, false)
	while ip == "" and t < wait:
		await get_tree().process_frame
		t += get_process_delta_time()
		ip = _pick_room(skip_name, false)
	if ip == "":
		return false
	return await join(ip, team_size, 4.0)


## 听到的房间里挑一间同一张图的（人最多的）；merge = 并房口径：对方人比我多，或也只有一人、名字排在我前面（两边算出来只会一边并过去）
func _pick_room(skip_name: String, merge: bool) -> String:
	var best := ""
	var best_n := -1
	for ip: String in rooms.keys():
		var info: Dictionary = rooms[ip]
		var nm := str(info.get("name", ""))
		var n := int(info.get("count", 0))
		if str(info.get("map", "")) != map_id or nm == my_name or nm == skip_name or n >= MAX_PLAYERS:
			continue
		if merge and not (n > 1 or nm < my_name):
			continue
		if n > best_n:
			best_n = n
			best = ip
	return best


@rpc("any_peer", "call_remote", "reliable")
func _hello(nick: String, size: int, realm: int, map: String, hero: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	# 2026-11-24：不是同一张图的不收（直连 IP 加错房间时）
	if map != map_id:
		_deny.rpc_id(id, "这间房在别的禁地")
		return
	size = 4 if size >= 4 else (2 if size >= 2 else 1)
	players[id] = {"name": nick.substr(0, 12), "team": _assign_team(size), "size": size, "realm": realm, "map": map, "hero": hero}
	# 2026-11-20：第三个参数原来是房主的局内时间，现在发房间时钟（中途加入的人照它算传送阵轮换和裂隙）
	# 房主回了主城（不在大世界里）：地形和掉落从房间记录里拿
	var drops: Array = raid.net_drop_list() if raid != null else (_log_drops.values() if _log_on else [])
	var dug: Dictionary = _world_dug() if raid != null else (_log_dug if _log_on else {})
	var blasts: Array = _log_blasts if raid == null and _log_on else []
	_welcome.rpc_id(id, seed_v, cleared, room_t, drops, dug, blasts)
	_roster.rpc(players)


## 2026-11-24：房主拒绝加入（地图对不上）
@rpc("authority", "call_remote", "reliable")
func _deny(reason: String) -> void:
	denied = reason


## 2026-11-24 REG：主角换了英雄（player.hero_changed）。在房间里时：房主直接改名单再广播，加入方请房主改
func _on_hero_changed(_id: String) -> void:
	if not active:
		return
	var h := _my_hero()
	if is_host:
		if players.has(my_id) and str((players[my_id] as Dictionary).get("hero", "")) != h:
			(players[my_id] as Dictionary)["hero"] = h
			_roster.rpc(players)
	else:
		_hero_set.rpc_id(1, h)


@rpc("any_peer", "call_remote", "reliable")
func _hero_set(hero: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) and str((players[id] as Dictionary).get("hero", "")) != hero:
		(players[id] as Dictionary)["hero"] = hero.substr(0, 24)
		_roster.rpc(players)


## 自己选的英雄 id（英雄系统 player.hero_id；没接上时为空 = 御剑）
func _my_hero() -> String:
	if player == null:
		return ""
	var h: Variant = player.get("hero_id")
	return String(h) if h != null else ""


@rpc("authority", "call_remote", "reliable")
func _welcome(seed_i: int, cleared_lairs: Array, run_t: float, drops: Array, dug: Dictionary, blasts: Array) -> void:
	pending_drops = drops
	pending_dug = dug
	pending_blasts = blasts
	seed_v = seed_i
	cleared = cleared_lairs
	host_run_t = run_t
	room_t = run_t        # 房主的房间时钟
	welcomed = true


## 房主每 10 秒校一次房间时钟（各自累加会慢慢差开）
## 2026-11-20 修：往前校照收；往回校小于 1 秒的不理（多半是路上的延迟），大的也不越过刚走过的整分钟——
## 传送阵轮换（300 秒）和裂隙开合（420 / 540 秒）都落在整分钟上，已经换过 / 开合过的不倒回去再来一遍
@rpc("authority", "call_remote", "unreliable")
func _clock(t: float) -> void:
	if t >= room_t:
		room_t = t
	elif room_t - t > 1.0:
		room_t = maxf(t, floorf(room_t / 60.0) * 60.0)


## （2026-12-10 房主退出大世界但房间不散的 keep_room 删了：老的开房 / 入房流程删掉后没人调；不是 @rpc，RPC 顺序不变）


## 2026-11-20 修：房主在主城时记下别人破开的地形。飞行通道直接折成破坏表的格子（同 block_world.dig，只是不看原地形多高——
## 表里存的是「高度上限」，原本就更低的格子不受影响）；斗法炸坑要按地形算，先记下来，等有了世界再炸
func _log_dig(pos: Vector3, radius: float, floor_y: float, bowl: bool) -> void:
	if bowl:
		for b: Array in _log_blasts:
			if (b[0] as Vector3).distance_to(pos) < 3.0:
				b[1] = maxf(float(b[1]), radius)
				return
		if _log_blasts.size() < LOG_BLAST_MAX:
			_log_blasts.append([pos, clampf(radius, 1.0, 6.0)])
		return
	var r := clampf(radius, 0.5, 8.0)
	var fy := floorf(floor_y / World.STEP) * World.STEP
	var n := int(ceilf(r / World.CELL))
	var cx := int(floorf(pos.x / World.CELL))
	var cz := int(floorf(pos.z / World.CELL))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var k := Vector2i(cx + dx, cz + dz)
			if Vector2((float(k.x) + 0.5) * World.CELL - pos.x, (float(k.y) + 0.5) * World.CELL - pos.z).length() > r:
				continue
			if not _log_dug.has(k) or float(_log_dug[k]) > fy:
				_log_dug[k] = fy


@rpc("any_peer", "call_remote", "reliable")
func _left() -> void:
	_drop_remote(multiplayer.get_remote_sender_id())


@rpc("authority", "call_local", "reliable")
func _roster(list: Dictionary) -> void:
	players = list
	for id: int in remotes.keys():
		if not players.has(id):
			_drop_remote(id)
		elif is_instance_valid(remotes[id]):
			(remotes[id] as Remote).set_info(players[id], is_mate(id))
	roster_changed.emit()


# ---------- 进出大世界 ----------

func enter_world(r: Node3D) -> void:
	raid = r
	_world_node = r
	if _log_on:
		# 2026-11-20 修：房主回到自己开着的房间——接上回主城这段时间记下的地形和掉落（raid_manager 建好后照中途加入那样取走）
		pending_drops = _log_drops.values()
		_log_on = false
		_log_dug = {}
		_log_blasts = []
		_log_drops = {}
	if active and is_host and players.has(my_id) and bool((players[my_id] as Dictionary).get("away", false)):
		# 重新入队（这次选的人数；原来的队已经被中途加入的人补满了就另开一队），撤掉「不在场」
		var me: Dictionary = players[my_id]
		me["size"] = team_size
		me["team"] = _assign_team(team_size)
		me["hero"] = _my_hero()      # 2026-11-24 F_mgr（net-11）：在主城换过英雄 / 境界的，别人那边按新的建木偶
		me["realm"] = player.realm_idx
		me.erase("away")
		_roster.rpc(players)
	if not player.melee.combat_event.is_connected(_on_combat_event):
		player.melee.combat_event.connect(_on_combat_event)
	_meta_take()


func leave_world() -> void:
	if raid != null:
		_meta_back()
	raid = null
	for id: int in remotes.keys():
		if is_instance_valid(remotes[id]):
			(remotes[id] as Node).queue_free()
	remotes.clear()


## 主角身上的 meta "net"（kit_canghong 发剑气画面用）：进了世界的这份接过去，离开时还给原来那份
var _meta_prev: Object = null


func _meta_take() -> void:
	if player == null or not is_instance_valid(player):
		return
	var cur: Variant = player.get_meta("net") if player.has_meta("net") else null
	if cur == self:
		return
	_meta_prev = cur as Object if cur != null and is_instance_valid(cur) else null
	player.set_meta("net", self)


func _meta_back() -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.has_meta("net") and player.get_meta("net") == self and _meta_prev != null and is_instance_valid(_meta_prev):
		player.set_meta("net", _meta_prev)
	_meta_prev = null


func _drop_remote(id: int) -> void:
	if remotes.has(id):
		if is_instance_valid(remotes[id]):
			(remotes[id] as Node).queue_free()
		remotes.erase(id)


func _remote(id: int) -> Remote:
	if remotes.has(id) and is_instance_valid(remotes[id]):
		return remotes[id]
	if raid == null or not players.has(id):
		return null
	var r := Remote.new()
	r.net = self
	r.peer_id = id
	r.player = player
	raid.add_child(r)
	r.set_info(players[id], is_mate(id))
	remotes[id] = r
	return r


# ---------- 每帧：发自己的状态、自己名下的怪 ----------

func _process(dt: float) -> void:
	_tick_discovery(dt)
	if active:
		# 2026-11-20 修：按真实时间走（顿帧 / 慢动作把 Engine.time_scale 压低时 dt 也跟着缩，各人的房间时钟会差开）
		room_t += dt / maxf(Engine.time_scale, 0.01)
		if is_host and WORLD_MAPS.has(map_id):
			room_t = WorldClock.now()      # 2026-12-10 常驻世界：撑着的人按系统时钟走（每 10 秒照旧校给别人）
		if is_host and players.size() > 1:
			_clock_t -= dt
			if _clock_t <= 0.0:
				_clock_t = 10.0
				_clock.rpc(room_t)
	# 2026-12-10 常驻世界：只有自己一个人撑着这张图时，隔一会儿听一下局域网里有没有另一份，有就并过去（_try_merge）
	if active and is_host and not migrating and raid != null and WORLD_MAPS.has(map_id) and players.size() <= 1 and not OS.has_feature("web"):
		_merge_t -= dt
		if _merge_t <= 0.0:
			_merge_t = MERGE_EVERY
			if _udp_in == null:
				start_discovery()      # 先开耳朵（同一台机器上双开时端口被占、开不起来，就隔一轮再试，不每帧重绑）
			else:
				_try_merge()
	if not active or raid == null or player == null or get_tree().paused:
		return
	_state_t -= dt
	if _state_t <= 0.0:
		_state_t = 1.0 / STATE_HZ
		var rig := player.melee.rig
		var flags := (1 if player.caster.channeling else 0) | (2 if player.air.in_clash() else 0) \
				| player.air.pvp_flags()      # 2026-11-23 真人对打：位 3 = 正被打飞
		_state.rpc(player.global_position, player.visual.rotation.y, int(player.st), player.realm_idx,
				player.melee.hp, rig.last_name, rig.play_n, int(raid.lv), player.velocity, flags)
	_proj_budget = minf(_proj_budget + PROJ_PER_SEC * dt, PROJ_PER_SEC * 0.5)
	_mob_t -= dt
	if _mob_t <= 0.0:
		_mob_t = 1.0 / MOB_HZ
		var batch: Array = raid.net_mob_batch()
		if not batch.is_empty():
			_mobs.rpc(batch)
		# 我名下的 AI 道友（2026-11-20：只有本队编号最小的那位在算，别人看木偶，见 ally_team.gd）
		var ab: Array = raid.net_ally_batch()
		if not ab.is_empty():
			_allies.rpc(ab)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _state(pos: Vector3, yaw: float, st: int, realm: int, hp: float, pose: String, pose_n: int, lv: int, vel: Vector3, flags: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	var r := _remote(from)
	if r != null:
		if raid != null and player != null:
			pos = LoopData.near(pos, player.global_position)
		r.push_state(pos, yaw, st, realm, hp, pose, pose_n, lv, vel, flags)
		# 2026-11-24 F_mgr（net-13）：状态包位 5 = 觉醒中。他那边觉醒提前结束了（大罡剑阵 / 万剑归宗收尾 end_awaken）：
		# 这边的觉醒描边 / 空间波动跟着收（原来 air_awaken 那一下给了固定 14 秒）
		var was := int(_awake_bits.get(from, 0))
		_awake_bits[from] = (flags & 32)
		if was != 0 and (flags & 32) == 0:
			r.awaken_stop()      # 2026-11-24 REG：原来在这里直接改 _awake_fx.left，改走木偶自己的接口


# ---------- 表现同步：飞剑 / 法术、打击特效 ----------

## 把一个目标节点写成能过网的引用：[0] 没有 · [1, 玩家编号] · [2, 怪的主人, 怪编号]
func ref_of(n: Variant) -> Array:
	if n == null or not is_instance_valid(n):
		return [0]
	if n is Remote:
		return [1, (n as Remote).peer_id]
	if n == player:
		return [1, my_id]
	if n.get("net_id") != null and n.get("puppet") != null:
		return [2, int(n.net_owner) if bool(n.puppet) else my_id, int(n.net_id)]
	return [0]


func node_of(ref: Array) -> Node3D:
	if ref.is_empty() or raid == null:
		return null
	match int(ref[0]):
		1:
			if int(ref[1]) == my_id:
				return player
			return remotes.get(int(ref[1])) as Node3D if is_instance_valid(remotes.get(int(ref[1]))) else null
		2:
			return raid.net_find_mob(int(ref[1]), int(ref[2]))
	return null


## 本机放了一柄飞剑 / 法术（spell_projectile.gd 的 launch 调过来）
func _on_proj(k: int, from: Vector3, tgt: Variant, aim: Vector3, opts: Dictionary) -> void:
	if not active or raid == null or players.size() < 2 or _proj_budget < 1.0:
		return
	_proj_budget -= 1.0
	var o := opts.duplicate()
	o.erase("dmg")
	_proj.rpc(k, from, ref_of(tgt), aim, o)


@rpc("any_peer", "call_remote", "unreliable")
func _proj(k: int, from: Vector3, tref: Array, aim: Vector3, opts: Dictionary) -> void:
	if raid == null or player == null:
		return
	var shift := LoopData.near(from, player.global_position) - from
	from += shift
	aim += shift
	if from.distance_to(player.global_position) > 260.0:
		return
	stat["proj"] = int(stat["proj"]) + 1
	opts["remote"] = true
	opts["ghost"] = true
	opts["dmg"] = 0.0
	opts["trauma"] = 0.0
	Proj.launch(player, k, from, node_of(tref), aim, opts)


const FX_KINDS := ["air_hit", "air_blocked", "air_launch", "air_crash", "air_vanish", "air_guard", "air_awaken", "air_skill",
		"parry", "block", "hit", "execute", "air_parry"]      # 2026-11-24 末尾加了 air_parry（苍鸿招架成功）：只能往后加，下标是过网的

## 本机的战斗事件（命中、击飞、砸地、瞬身、格挡…）：转发给别人画特效
func _on_combat_event(kind: String, info: Dictionary) -> void:
	if kind == "air_protect" or kind == "air_opener":
		_send_pvp(kind, info)
		return
	if not active or raid == null or players.size() < 2 or not FX_KINDS.has(kind):
		return
	var pos: Vector3 = info.get("pos", info.get("contact", player.center()))
	_fx.rpc(FX_KINDS.find(kind), pos, 1 if bool(info.get("heavy", false)) or bool(info.get("ground", false)) else 0)


@rpc("any_peer", "call_remote", "unreliable")
func _fx(kind_i: int, pos: Vector3, heavy: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	if raid == null or player == null:
		return
	pos = LoopData.near(pos, player.global_position)
	if pos.distance_to(player.global_position) > 200.0:
		return
	stat["fx"] = int(stat["fx"]) + 1
	var r: Variant = remotes.get(from)
	var col: Color = (r as Remote).qi if is_instance_valid(r) else Color.WHITE
	match str(FX_KINDS[clampi(kind_i, 0, FX_KINDS.size() - 1)]):
		"air_hit", "hit":
			Vfx.impact(pos, Vector3.RIGHT, col, 4 if heavy == 1 else 0)
			if heavy == 1:
				Vfx.shockwave(pos, Vector3.UP, col, 1.2)
		"air_blocked", "block", "parry":
			Vfx.blade_clash(pos, Vector3.UP, 0.8)
		"air_parry":
			Vfx.blade_clash(pos, Vector3.UP, 1.3)
			Vfx.vanish(pos, col)
		"air_guard":
			# 别的玩家护体挡下一击：接触点的火星 + 一圈空气波动（人往后滑由位置同步带过来）
			Vfx.blade_clash(pos, Vector3.UP, 0.8)
			Vfx.space_ring(pos, 1.6 if heavy == 1 else 1.1, col, 0.32, 0.03)
		"air_launch", "execute":
			Vfx.launch_ring(pos, Vector3.UP, col, 1.6)
			Vfx.shockwave(pos, Vector3.UP, Color.WHITE.lerp(col, 0.4), 2.0)
		"air_crash":
			Vfx.dun_slam(pos, col, 1.0)
			if heavy == 1:
				Vfx.ground_break(pos, 1.0, 5.0)
		"air_vanish":
			Vfx.vanish(pos, col)
		"air_awaken":
			Vfx.breakthrough(pos - Vector3.UP * 0.9, col, 1.0)
			if is_instance_valid(r):
				(r as Remote).awaken_fx(14.0)      # 和 air_melee.gd 的 AWAKE_DUR 一致
		"air_skill":
			Vfx.cast_flash(pos, col, 1.0)


# ---------- 真人对打：保护 / 起手预告（2026-11-23，规则见 air_moves.gd 的「真人对打」） ----------

## 本机主角进了起身保护（或保护结束了），或者正朝某个玩家近身出手：告诉别人
func _send_pvp(kind: String, info: Dictionary) -> void:
	if not active or _peer == null or raid == null or players.size() < 2:
		return
	if kind == "air_protect":
		_pvp.rpc(0, float(info.get("t", 0.0)), Vector3.ZERO)
		return
	var to: Variant = info.get("to")
	if not is_instance_valid(to) or not (to is Remote) or (to as Remote).net != self:
		return
	var id: int = (to as Remote).peer_id
	if players.has(id) and not no_pvp(id):
		_pvp.rpc_id(id, 1, float(info.get("lead", 0.3)), info.get("pos", player.global_position) as Vector3)


## op：0 我进了保护（v 秒；0 = 我出手了，保护结束）· 1 我正朝你近身出手（v 秒后判定，pos = 我动身 / 现身的位置）
@rpc("any_peer", "call_remote", "reliable")
func _pvp(op: int, v: float, pos: Vector3) -> void:
	var from := multiplayer.get_remote_sender_id()
	var r: Variant = remotes.get(from)
	if raid == null or player == null or not is_instance_valid(r):
		return
	match op:
		0:
			(r as Remote).net_protect(clampf(v, 0.0, 2.0))
		1:
			if not no_pvp(from):
				(r as Remote).net_opener(clampf(v, 0.0, 2.0), LoopData.near(pos, player.global_position))


# ---------- 地形破坏 ----------

## 全屏播报（我结婴成功了）：发给房间里的其他人，他们那边在屏幕上方亮一条横幅（raid_manager.gd 的 net_announce）
func send_announce(title: String, line: String) -> void:
	if active and _peer != null and players.size() > 1:
		_announce.rpc(title, line)


@rpc("any_peer", "call_remote", "reliable")
func _announce(title: String, line: String) -> void:
	if raid != null:
		raid.net_announce(title.substr(0, 12), line.substr(0, 48))


## 2026-12-10 通用小消息：发给全房间（to_id = 0）或某一个人。tag 由各系统自己定（涩谷 Boss 用 "bk*"），data 只放基本类型 / 向量。
## reliable = false 走不保证到达、只保证顺序的通道（每秒几次的状态包用）。房里只有自己时什么都不发
func send_ext(tag: String, data: Array, reliable := true, to_id := 0) -> void:
	# 旧擂台和助战自检保留原标签，通用消息不得发往 SDK 房间。
	if not _lan_open or not active or _peer == null or players.size() <= 1 or to_id == my_id:
		return
	if to_id > 0:
		if reliable:
			_ext.rpc_id(to_id, tag, data)
		else:
			_ext_u.rpc_id(to_id, tag, data)
	elif reliable:
		_ext.rpc(tag, data)
	else:
		_ext_u.rpc(tag, data)


@rpc("any_peer", "call_remote", "reliable")
func _ext(tag: String, data: Array) -> void:
	# 特殊休战标签也必须在校验之后分派，避免旧回调写入正式房状态。
	if not _lan_open:
		return
	if tag == "ba_tr":
		# 2026-12-15 BA-01：他在打 Boss（或刚打完），还要休战几秒
		if not data.is_empty():
			Truce.peer_set(multiplayer.get_remote_sender_id(), float(data[0]))
		return
	ext_msg.emit(multiplayer.get_remote_sender_id(), tag, data)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ext_u(tag: String, data: Array) -> void:
	# 不可靠通道同样不能把未授权消息传给演出。
	if not _lan_open:
		return
	ext_msg.emit(multiplayer.get_remote_sender_id(), tag, data)


## 我破开了一片地形：让别人那边也削掉
## bowl = true：斗法炸出来的碗形坑（半径 radius）；false：飞行破开的平底通道（削到 floor_y）
func send_dig(pos: Vector3, radius: float, floor_y: float, bowl := false) -> void:
	if active and _peer != null and players.size() > 1:
		_dig.rpc(pos, radius, floor_y, bowl)


@rpc("any_peer", "call_remote", "reliable")
func _dig(pos: Vector3, radius: float, floor_y: float, bowl: bool) -> void:
	if raid == null:
		if _log_on:
			_log_dig(pos, radius, floor_y, bowl)    # 房主在主城：记进房间记录
		return
	if bowl:
		raid.level.remote_blast(pos, clampf(radius, 1.0, 6.0))
	elif raid.level.get("world") != null and (raid.level.get("world") as Object).has_method("dig"):      # 2026-12-10：旧金山关卡没有 world
		raid.level.world.dig(pos, clampf(radius, 0.5, 8.0), floor_y)


## 2026-12-10 修：大世界的破坏表；涩谷这类自己管破坏的关卡（city_world 没有 dug_table）给空表——原来直接调，别人一进涩谷房房主就报错、进不来
func _world_dug() -> Dictionary:
	var w: Variant = raid.level.get("world") if raid != null and is_instance_valid(raid) else null
	if w != null and (w as Object).has_method("dug_table"):
		return (w as Object).call("dug_table")
	return {}


# ---------- 怪打别的玩家 ----------

## 我名下的怪打中了别的玩家：发给他本人结算
func send_mob_attack(to_id: int, nid: int, dmg: float, heavy: bool, dir: Vector3) -> void:
	if not active or _peer == null:
		return
	if players.has(to_id):
		_mob_attack.rpc_id(to_id, nid, dmg, heavy, dir)


@rpc("any_peer", "call_remote", "reliable")
func _mob_attack(nid: int, dmg: float, heavy: bool, dir: Vector3) -> void:
	if raid != null:
		stat["mobhit"] = int(stat["mobhit"]) + 1
		raid.net_mob_attack(multiplayer.get_remote_sender_id(), nid, dmg, heavy, dir)


# ---------- 飞剑对波（玩家之间） ----------

## op：0 我进对波了，你也进 · 1 我累计顶了 v · 2 我判了胜负（v = 1 我赢）· 3 我正朝你连发飞剑（亮预警）
func send_clash(to_id: int, op: int, v: float) -> void:
	if not active or _peer == null:
		return
	if not players.has(to_id) or ((op == 0 or op == 3) and Truce.blocks(to_id)):
		return
	if op == 1:
		_clash_push.rpc_id(to_id, v)
	else:
		_clash.rpc_id(to_id, op, v)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _clash_push(v: float) -> void:
	var r: Variant = remotes.get(multiplayer.get_remote_sender_id())
	if is_instance_valid(r):
		(r as Remote).clash_their = v


@rpc("any_peer", "call_remote", "reliable")
func _clash(op: int, v: float) -> void:
	var from := multiplayer.get_remote_sender_id()
	var r: Variant = remotes.get(from)
	if raid == null or not is_instance_valid(r) or is_mate(from) or (op != 2 and Truce.blocks(from)):
		return
	match op:
		0:
			player.air.net_clash_begin(r, my_id < from)
		2:
			player.air.net_clash_result(v < 0.5)
		3:
			player.air.clash_warn(r)


# ---------- 掉落物（全房间共享，拾取向房主申请） ----------

func send_drop(nid: String, pos: Vector3, item: Dictionary, items: Array, title: String) -> void:
	if active and players.size() > 1:
		_drop.rpc(nid, pos, item, items, title)


@rpc("any_peer", "call_remote", "reliable")
func _drop(nid: String, pos: Vector3, item: Dictionary, items: Array, title: String) -> void:
	if raid != null:
		raid.net_drop(nid, pos, item, items, title)
	elif _log_on:
		_log_drops[nid] = [nid, pos, item, items, title]     # 房主在主城：记进房间记录


## 我想捡 nid：问房主
func send_claim(nid: String) -> void:
	if not active or _peer == null:
		return
	if is_host:
		_claim_on_host(nid, my_id)
	else:
		_claim.rpc_id(1, nid)


@rpc("any_peer", "call_remote", "reliable")
func _claim(nid: String) -> void:
	if is_host:
		_claim_on_host(nid, multiplayer.get_remote_sender_id())


func _claim_on_host(nid: String, by: int) -> void:
	if _claimed.has(nid):
		# 已经判给别人了。2026-11-24 F_mgr（net-8）：原来不回话，申请的人那边那件东西永远挂在地上（中途加入时快照里还有、其实已经被捡走的）——
		# 只回给他一个「不是你的」（by = -1），他那边把它收掉；别的人早就收到过真正的判决
		if by == my_id:
			if raid != null:
				raid.net_granted(nid, false)
		elif players.has(by):
			_granted.rpc_id(by, nid, -1)
		return
	_claimed[nid] = by
	_granted.rpc(nid, by)


@rpc("authority", "call_local", "reliable")
func _granted(nid: String, by: int) -> void:
	if raid != null:
		raid.net_granted(nid, by == my_id)
	elif _log_on:
		_log_drops.erase(nid)     # 房主在主城：被人捡走的从房间记录里划掉


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _mobs(batch: Array) -> void:
	if raid != null:
		raid.net_mob_apply(multiplayer.get_remote_sender_id(), batch)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _allies(batch: Array) -> void:
	if raid != null and batch.size() <= 3:
		raid.net_ally_apply(multiplayer.get_remote_sender_id(), batch)


# ---------- 英雄（2026-11-24 搜打撤 PvP）：招架结果回传 / 英雄技能的画面 ----------
## 联机协议变了（局域网所有人都要换包，新旧混连会对不上）：多了下面两个 RPC，FX_KINDS 末尾多了 air_parry，握手 _hello 多了英雄 id（主控加的）。
##   _hit_res(res, pos)：挨打的一方告诉出手的一方「你这一下的结果」，可靠。现在只发 res = 3「被招架」（苍鸿「回风」/「剑域」接住了这一下，
##                       见 air_melee._parry_counter → remote_player.notify_parried）；出手方收到后自己硬直 0.5 秒（air_melee.net_parried）。
##                       招架是挨打的一方按自己那边的状态判的（和别的受击一样），反斩那一下照常走 _hit 打过去。
##                       以后要回传「被护体挡下 / 被瞬身闪开」也走它（预留 1 / 2，现在不发）
##   _hero_fx(kind, pos, dir, roll)：英雄技能里不走飞剑同步的画面（苍鸿的新月剑气 1 / 天斩 2），不可靠；别人那边只画、不判伤害
##                       （伤害照旧由出手方打到木偶上时走 _hit）
const HIT_RES_PARRIED := 3


func send_hit_res(to_id: int, res: int, pos: Vector3) -> void:
	if not active or _peer == null or not players.has(to_id):
		return
	_hit_res.rpc_id(to_id, res, pos)


@rpc("any_peer", "call_remote", "reliable")
func _hit_res(res: int, _pos: Vector3) -> void:
	var from := multiplayer.get_remote_sender_id()
	if raid == null or player == null or is_mate(from):
		return
	var r := _remote(from)
	if res == HIT_RES_PARRIED and r != null:
		stat["parried"] = int(stat.get("parried", 0)) + 1
		player.air.net_parried(r)


func send_hero_fx(kind: int, pos: Vector3, dir: Vector3, roll: float) -> void:
	if not active or _peer == null or raid == null or players.size() < 2:
		return
	_hero_fx.rpc(kind, pos, dir, roll)


@rpc("any_peer", "call_remote", "unreliable")
func _hero_fx(kind: int, pos: Vector3, dir: Vector3, roll: float) -> void:
	var from := multiplayer.get_remote_sender_id()
	if raid == null or player == null:
		return
	pos = LoopData.near(pos, player.global_position)
	if pos.distance_to(player.global_position) > 200.0:
		return
	var r: Variant = remotes.get(from)
	var col: Color = (r as Remote).qi if is_instance_valid(r) else Color.WHITE
	if kind == 1 or kind == 2:
		var ks: GDScript = load("res://scripts/kit_canghong.gd")
		if ks != null:
			ks.call("remote_wave", pos, dir, roll, kind == 2, col)
	elif kind >= 10:
		# 2026-11-25 TSB 式重做：新英雄技能的画面按号段转给各自的技能脚本（hero_fx.gd 的 remote）
		var hf: GDScript = load("res://scripts/hero_fx.gd")
		if hf != null:
			hf.call("remote", kind, pos, dir, roll, col)


# ---------- 2026-11-30 化龙三期 §四（工作者 S）：召出的飞龙（scripts/heroes/dragon_summon.gd）----------
## 召唤者本机模拟（权威），每 0.1 秒 _sum_state 一包（st = [编号, 龙头, 速度, 阶段 | 配色 | 血条 | 动作, 血量比例, 最近 3 个事件, 熟练, 境界, 血量上限]），
## 别人那边按包建木偶、延后插值（dragon_summon.net_state）；别人打到木偶 → _sum_hit 发给召唤者扣血（u = 招式单位，已按境界差折好）；
## 飞龙打人照常走 _hit（附加表多一个 sum = 编号：受击方把来源认成那条龙的木偶）。擂台（arena_net 继承这里）一样用。协议多了两个 RPC
const SUM_PATH := "res://scripts/heroes/dragon_summon.gd"


func send_sum_state(st: Array) -> void:
	if not active or _peer == null or raid == null or players.size() < 2:
		return
	_sum_state.rpc(st)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _sum_state(st: Array) -> void:
	var from := multiplayer.get_remote_sender_id()
	if raid == null or player == null or st.size() < 8 or not (st[1] is Vector3):
		return
	var h: Vector3 = st[1]
	var nh := LoopData.near(h, player.global_position)
	if nh.distance_to(player.global_position) > 260.0:
		return
	var lib: GDScript = load(SUM_PATH)
	if lib != null:
		lib.call("net_state", self, from, st, nh - h)


func send_sum_hit(to_id: int, sum_id: int, u: float, dir: Vector3, heavy: bool) -> void:
	if not active or _peer == null or not players.has(to_id) or Truce.blocks(to_id):
		return
	_sum_hit.rpc_id(to_id, sum_id, u, dir, heavy)


@rpc("any_peer", "call_remote", "reliable")
func _sum_hit(sum_id: int, u: float, dir: Vector3, heavy: bool) -> void:
	var from := multiplayer.get_remote_sender_id()
	if raid == null or no_pvp(from):
		return
	var lib: GDScript = load(SUM_PATH)
	if lib != null:
		lib.call("net_hit", self, from, sum_id, u, dir, heavy)


## 飞龙打过来的一下（_hit 的附加表带 sum）：来源认成那条龙的木偶（护体朝它、瞬身绕到它身后、索敌优先它）；找不到就照旧是召唤者
func _sum_src(src: Node3D, from: int, ext: Dictionary) -> Node3D:
	if not ext.has("sum"):
		return src
	var lib: GDScript = load(SUM_PATH)
	var sp: Variant = lib.call("puppet_of", get_tree(), from, int(ext["sum"])) if lib != null else null
	return sp as Node3D if is_instance_valid(sp) and sp is Node3D else src


# ---------- 命中 ----------

const SUP_MAX := 6.0      # 神识压制一次最多几秒（对面发来的数封顶）


## 神识压制的秒数：发的时候从命中参数里取（没有 = 0）/ 收的时候从附加表里取并封顶。拆出来给走查直接验（fz_walk 的 fz_r）
static func sup_out(info: Dictionary) -> float:
	return maxf(float(info.get("sup", 0.0)), 0.0)


static func sup_in(ext: Dictionary) -> float:
	return clampf(float(ext.get("sup", 0.0)), 0.0, SUP_MAX) if ext.has("sup") else 0.0


## 我打中了别的玩家（打在他的木偶上）：把这一下发给他，由他那边结算
func send_hit(to_id: int, info: Dictionary) -> void:
	if not active or _peer == null or not players.has(to_id):     # 2026-11-21 QA BUG-06：对方已离开就不发
		return
	if Truce.blocks(to_id):
		Truce.stat["out"] = int(Truce.stat["out"]) + 1
		return      # 2026-12-15 BA-01：Boss 战里玩家之间打不着
	# 2026-11-25 多带一个附加表（协议变了）：破防 brk、真人硬直 pstun（秒）、冻结 freeze（秒）—— 英雄技能要的，没有就是空表
	var ext := {}
	if bool(info.get("brk", false)):
		ext["brk"] = true
	if float(info.get("pstun", 0.0)) > 0.0:
		ext["pstun"] = float(info["pstun"])
	if float(info.get("freeze", 0.0)) > 0.0:
		ext["freeze"] = float(info["freeze"])
	if int(info.get("sum", 0)) != 0:
		ext["sum"] = int(info["sum"])      # 三期 §四：召出的飞龙打的（受击方把来源认成龙的木偶）
	var sup := sup_out(info)
	if sup > 0.0:
		ext["sup"] = sup                   # 2026-12-01 神识压制（佛掌 R）：秒数；这一下可以没有伤害（dmg 0 = 只压制）
	if bool(info.get("fj", false)):
		ext["fj"] = true
	if bool(info.get("inh", false)):
		ext["inh"] = true      # 2026-12-03 传承的招打的：受击方被打飞砸地 / 撞墙只算一点（air_melee.CRASH_INH；老包不认这个键，照老规矩扣）
	if bool(info.get("chip", false)):
		ext["chip"] = true    # 2026-12-01 法诀斗法：阵里的持续伤害只扣血不打断（老包不认，照常硬直）      # 2026-12-01 法诀斗法：这一下是法诀打的（受击方的破法要认它；老包不认这个键，不影响）
	_hit.rpc_id(to_id, float(info.get("dmg", 0.0)), info.get("dir", Vector3.FORWARD) as Vector3, float(info.get("kb", 3.0)),
			bool(info.get("heavy", false)), str(info.get("launch", "")), bool(info.get("ranged", false)), ext)


@rpc("any_peer", "call_remote", "reliable")
func _hit(dmg: float, dir: Vector3, kb: float, heavy: bool, launch: String, ranged: bool, ext: Dictionary = {}) -> void:
	var from := multiplayer.get_remote_sender_id()
	if raid == null or is_mate(from):
		return
	if Truce.blocks(from):
		Truce.stat["in"] = int(Truce.stat["in"]) + 1
		return
	var clean := {}
	if bool(ext.get("brk", false)):
		clean["brk"] = true
	if ext.has("pstun"):
		clean["pstun"] = clampf(float(ext["pstun"]), 0.0, 1.4)
	if ext.has("freeze"):
		clean["freeze"] = clampf(float(ext["freeze"]), 0.0, 2.5)
	var sup := sup_in(ext)
	if sup > 0.0 and player != null and player.air != null and not player.dead:
		# 2026-12-01 神识压制（佛掌 R）：不走受击结算（没有伤害、不硬直），直接记在自己的 air_melee 上；只压制的包到这里就完
		player.air.suppress(sup)
		if dmg <= 0.0:
			return
	if bool(ext.get("chip", false)):
		clean["chip"] = true
	if bool(ext.get("inh", false)):
		clean["inh"] = true
	Combat.net_ext = clean
	var src := _remote(from)
	# 2026-12-01 法诀斗法：本机刚把这道法术的画面挡下 / 弹回了（或这一刻正按着「御」）→ 这一下伤害抵掉（scripts/fajue/fj_guard.gd）
	if bool(ext.get("fj", false)) and player != null and player.get("fajue") != null:
		var fg: Variant = (player.get("fajue") as Node).get("guard")
		if fg != null and is_instance_valid(fg) and bool((fg as Node).call("absorb_net", {"dir": dir})):
			Combat.net_ext = {}
			return
	if player != null and player.air != null and player.air.has_method("dragon_held") and bool(player.air.call("dragon_held")):
		player.air.call("dragon_release", src, "hit")      # 三期 §五：叼着我的那条龙砸下来了（op 2 先到；这里兜底，别让被擒状态把这一下挡掉）
	raid.net_take_hit(_sum_src(src, from, ext), from, dmg, dir, kb, heavy, launch, ranged)      # 三期 §四：飞龙打的 → 来源 = 龙的木偶
	Combat.net_ext = {}


# ---------- 2026-11-30 化龙三期 §五（工作者 G）：驭龙的神龙降世叼住别的玩家 ----------
## 攻方（kit_dragon.gulp_hold / gulp_release）→ 被叼的那个人：op 1 叼住（t = 最长多久，超时他自己放开）/ 0 放开（被打断）/
## 2 放开、紧接着砸地（后面跟一个 _hit，照常结算）；他那边叼不住（正闪现 / 无敌 / 也是神龙…）回 op 3 给攻方（kit.net_gulp_refused）。
## 被叼的那边：air_melee.dragon_hold(他的木偶, t) —— 被擒、免控、贴在他木偶（remote_player.dragon_mouth）的龙嘴上；
## 他掉线（木偶没了）/ 他不是神龙了 / 超时 都自己放开。擂台（arena_net 继承这里）一样用。协议多了一个 RPC：新旧版本不能混着连
const DHOLD_OFF := 0
const DHOLD_ON := 1
const DHOLD_SLAM := 2
const DHOLD_REFUSE := 3
var dhold_stat := {"on": 0, "off": 0, "slam": 0, "refuse_sent": 0, "refuse_got": 0}


func send_dragon_hold(to_id: int, op: int, t := 0.0) -> void:
	if not active or _peer == null or not players.has(to_id) or not is_inside_tree() or (op == DHOLD_ON and Truce.blocks(to_id)):
		return
	_dhold.rpc_id(to_id, op, t)


@rpc("any_peer", "call_remote", "reliable")
func _dhold(op: int, t: float) -> void:
	var from := multiplayer.get_remote_sender_id()
	if raid == null or player == null or is_mate(from):
		return
	match op:
		DHOLD_ON:
			dhold_stat["on"] = int(dhold_stat["on"]) + 1
			var r := _remote(from)
			var ok: bool = not Truce.blocks(from) and r != null and player.air != null and player.air.has_method("dragon_hold") 					and bool(player.air.call("dragon_hold", r, clampf(t, 0.5, 6.0)))
			if not ok:
				dhold_stat["refuse_sent"] = int(dhold_stat["refuse_sent"]) + 1
				_dhold.rpc_id(from, DHOLD_REFUSE, 0.0)
		DHOLD_OFF, DHOLD_SLAM:
			dhold_stat["slam" if op == DHOLD_SLAM else "off"] = int(dhold_stat["slam" if op == DHOLD_SLAM else "off"]) + 1
			if player.air != null and player.air.has_method("dragon_release"):
				player.air.call("dragon_release", remotes.get(from), "slam" if op == DHOLD_SLAM else "off")
		DHOLD_REFUSE:
			dhold_stat["refuse_got"] = int(dhold_stat["refuse_got"]) + 1
			if player.kit != null and player.kit.has_method("net_gulp_refused"):
				player.kit.call("net_gulp_refused", from)


## 我打中了别人名下的怪：发给怪的主人结算
func send_mob_hit(owner_id: int, nid: int, dmg: float, dir: Vector3, heavy: bool, launch: String, kb: float) -> void:
	# 2026-11-21 QA BUG-06：怪的主人已经离开房间（他名下怪的木偶要 1.5 秒才回收，这期间还会被打）就不发，
	# 以前每打一下报一次「Attempt to call RPC with unknown peer ID」
	if not active or _peer == null or not players.has(owner_id):
		return
	_mob_hit.rpc_id(owner_id, nid, dmg, dir, heavy, launch, kb)


@rpc("any_peer", "call_remote", "reliable")
func _mob_hit(nid: int, dmg: float, dir: Vector3, heavy: bool, launch: String, kb: float) -> void:
	if raid != null:
		raid.net_mob_take(multiplayer.get_remote_sender_id(), nid, dmg, dir, heavy, launch, kb)


## 我名下的怪死了：告诉所有人（木偶播死亡、巢穴 Boss 记清、附近的队友 / 补刀的人分心得）
func send_mob_dead(nid: int, pos: Vector3, lv: int, xp_k: float, lair: int, last_hitter: int) -> void:
	if not active or _peer == null:
		return
	if lair >= 0 and is_host and not cleared.has(lair):
		cleared.append(lair)
	_mob_dead.rpc(nid, pos, lv, xp_k, lair, last_hitter)


@rpc("any_peer", "call_remote", "reliable")
func _mob_dead(nid: int, pos: Vector3, lv: int, xp_k: float, lair: int, last_hitter: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	if lair >= 0 and is_host and not cleared.has(lair):
		cleared.append(lair)
	if raid != null:
		raid.net_mob_died(from, nid, pos, lv, xp_k, lair, last_hitter == my_id or is_mate(from))


# ---- 新图首领（ExBoss）：房主仲裁归属 + 技能画面 ----
## 2026-11-24 E_core 原是搜打撤（extract_manager）专用的一整块；2026-11-25 W2b（主干解耦）只留首领这几条，
## 箱子 / 钥匙房的门 / 救人 / 天工师 / 中途加入同步（_ex_sync）/ 刷怪点死亡记录都删了（主干新图跑老修仙玩法：
## 搜点走 raid_search 的 §s 小消息、刷怪点走老的 send_mob_dead lair ≤ -2、陨落跟大世界一样）。
## 收到后一律先问 raid 有没有对应的回调（老大世界 raid_manager / 擂台 arena_duel 没有，收到了也什么都不做）。
## 协议变了（删了 RPC）：主干包和 extraction-pvp 分支的包不能在局域网里混着连。
##   ex_boss_claim(首领号, 重生秒) 走近要刷先问房主：有主（主人还在房里）→ 回申请人 net_ex_boss_owner(号, 主人, -1e9)；
##     还在冷却 → 回 net_ex_boss_owner(号, 0, 倒下时刻)；否则批给他，全房广播 net_ex_boss_owner(号, 他, -1e9)
##   ex_boss_release(首领号) 批给我了但我不刷：放手
##   ex_boss_dead(首领号, 房间时刻, 击杀者) 首领倒下（重生按它算）→ 别人那边 net_ex_boss_dead(from, 号, 时刻, 击杀者)
##   ex_boss_fx(怪编号, 种类, 参数) 首领技能的画面（可靠）→ 别人那边 net_ex_boss_fx(from, 怪编号, 种类, 参数) → 首领木偶的 ExBoss.play_remote
##   主人掉线 / 房主回主城：房主把他名下的首领放掉（_ex_boss_peer_gone），之后谁走近谁再申请
##   中途加入的人不另发同步：他走近首领时申请，房主按记录回「有主 / 冷却到几时」
var _ex_seed := -1              # 这几张表记的是哪一间房（种子变了 = 换房了，清空）
var _ex_bosses := {}            # 房主：首领号 → 倒下的房间时刻
var _ex_boss_own := {}          # 房主：首领号 → 批给谁刷了（主人；倒下 / 主人离开就划掉）


func _ex_tab() -> void:
	if _ex_seed != seed_v:
		_ex_seed = seed_v
		_ex_bosses = {}
		_ex_boss_own = {}


## 房主：id 离开了房间（断线 / 房主自己回主城）——他名下的首领不再算有主
func _ex_boss_peer_gone(id: int) -> void:
	if not is_host or _ex_seed != seed_v:
		return
	for k: Variant in _ex_boss_own.keys():
		if int(_ex_boss_own[k]) == id:
			_ex_boss_own.erase(k)


func _ex_raid(m: String) -> bool:
	return raid != null and is_instance_valid(raid) and raid.has_method(m)


func ex_boss_dead(idx: int, t: float, killer: int) -> void:
	if not active or _peer == null:
		return
	if is_host:
		_ex_tab()
		_ex_bosses[idx] = t
		_ex_boss_own.erase(idx)
	if players.size() > 1:
		_ex_boss_dead.rpc(idx, t, killer)


@rpc("any_peer", "call_remote", "reliable")
func _ex_boss_dead(idx: int, t: float, killer: int) -> void:
	if is_host:
		_ex_tab()
		_ex_bosses[idx] = t
		_ex_boss_own.erase(idx)
	if _ex_raid("net_ex_boss_dead"):
		raid.net_ex_boss_dead(multiplayer.get_remote_sender_id(), idx, t, killer)


## 2026-11-24 F_mgr（rules-3 / net-3）：走近刷首领 / 按祭台召唤先问房主。同一只同一时刻只有一个主人——
## 有主（主人还在房里）不批、回给申请人「谁是主人」；还在冷却（倒下时刻 + respawn）不批、回「倒下的时刻」；否则批给他并广播主人
func ex_boss_claim(idx: int, respawn: float) -> void:
	if not active or _peer == null:
		return
	if is_host:
		_ex_boss_judge(idx, my_id, respawn)
	else:
		_ex_boss_claim.rpc_id(1, idx, respawn)


@rpc("any_peer", "call_remote", "reliable")
func _ex_boss_claim(idx: int, respawn: float) -> void:
	if is_host:
		_ex_boss_judge(idx, multiplayer.get_remote_sender_id(), respawn)


func _ex_boss_judge(idx: int, by: int, respawn: float) -> void:
	_ex_tab()
	var own := int(_ex_boss_own.get(idx, 0))
	var deny_owner := 0
	var deny_t := -1.0e9
	if own != 0 and own != by and players.has(own) and not bool((players[own] as Dictionary).get("away", false)):
		deny_owner = own
	elif _ex_bosses.has(idx) and room_t < float(_ex_bosses[idx]) + respawn - 1.0:
		deny_t = float(_ex_bosses[idx])
	if deny_owner != 0 or deny_t > -1.0e8:
		if by == my_id:
			if _ex_raid("net_ex_boss_owner"):
				raid.net_ex_boss_owner(idx, deny_owner, deny_t)
		elif players.has(by):
			_ex_boss_owner.rpc_id(by, idx, deny_owner, deny_t)
		return
	_ex_boss_own[idx] = by
	_ex_boss_owner.rpc(idx, by, -1.0e9)


@rpc("authority", "call_local", "reliable")
func _ex_boss_owner(idx: int, owner: int, dead_t: float) -> void:
	if _ex_raid("net_ex_boss_owner"):
		raid.net_ex_boss_owner(idx, owner, dead_t)


## 批给我了但我不刷（已经结算 / 场上已经有一只）：放手
func ex_boss_release(idx: int) -> void:
	if not active or _peer == null:
		return
	if is_host:
		_ex_boss_free(idx, my_id)
	else:
		_ex_boss_release.rpc_id(1, idx)


@rpc("any_peer", "call_remote", "reliable")
func _ex_boss_release(idx: int) -> void:
	if is_host:
		_ex_boss_free(idx, multiplayer.get_remote_sender_id())


func _ex_boss_free(idx: int, by: int) -> void:
	_ex_tab()
	if int(_ex_boss_own.get(idx, 0)) == by:
		_ex_boss_own.erase(idx)


func ex_boss_fx(nid: int, kind: String, params: Dictionary) -> void:
	if active and _peer != null and players.size() > 1:
		_ex_boss_fx.rpc(nid, kind, params)


@rpc("any_peer", "call_remote", "reliable")
func _ex_boss_fx(nid: int, kind: String, params: Dictionary) -> void:
	if _ex_raid("net_ex_boss_fx"):
		raid.net_ex_boss_fx(multiplayer.get_remote_sender_id(), nid, kind, params)


# ---------- 2026-11-25 场景破坏（scripts/destruct.gd）----------
## 新图（沙海古墟 / 天工秘所）和擂台的场景破坏不走上面的 send_dig（那是老大世界的破坏表）：按「操作」同步 ——
## 谁打坏的谁广播一条（kind 0 爆破：a 位置 b 去向 r 半径；2 爆破（浅坑）；1 犁沟：a 起点 b 终点 r 宽），各机照同一套规则各自算；
## 房主把这间房的操作记下来（_dx_log，同一处重复的不记：结果是幂等的）。原来中途加入的人进图时来要一次（_dx_sync_req → _dx_sync）、按顺序重放；
## 2026-12-10 发请求的 dx_sync_req() / 房主自己重放的 dx_local_log() 随新图删了（只有新图进图时调），现在没人发 _dx_sync_req。
## 两个 RPC 留着没删：删了 RPC 编号会变。
## 协议多了三个 RPC（_dx / _dx_sync_req / _dx_sync）：新旧版本不能混着连。
const DxLib := preload("res://scripts/destruct.gd")
const DX_LOG_MAX := 800
var _dx_seed := -1
var _dx_log: Array = []          # 房主：[[kind, a, b, r, power], ...]


func _dx_tab() -> void:
	if _dx_seed != seed_v:
		_dx_seed = seed_v
		_dx_log = []


func _dx_note(kind: int, a: Vector3, b: Vector3, r: float, power: float) -> void:
	if not is_host:
		return
	_dx_tab()
	for e: Array in _dx_log:
		if int(e[0]) == kind and absf(float(e[3]) - r) < 0.3 and (e[1] as Vector3).distance_to(a) < 0.75 				and (kind != 1 or (e[2] as Vector3).distance_to(b) < 0.75):
			return
	if _dx_log.size() < DX_LOG_MAX:
		_dx_log.append([kind, a, b, r, power])


## 我这边打坏了一处：记下来（房主）、告诉别人
func dx_send(kind: int, a: Vector3, b: Vector3, r: float, power: float) -> void:
	if not active or _peer == null:
		return
	_dx_note(kind, a, b, r, power)
	if players.size() > 1:
		_dx.rpc(kind, a, b, r, power)


@rpc("any_peer", "call_remote", "reliable")
func _dx(kind: int, a: Vector3, b: Vector3, r: float, power: float) -> void:
	r = clampf(r, 0.5, 16.0)
	power = clampf(power, 0.2, 3.0)
	_dx_note(kind, a, b, r, power)
	if raid != null and is_instance_valid(raid):
		DxLib.net_apply(kind, a, b, r, power)


@rpc("any_peer", "call_remote", "reliable")
func _dx_sync_req() -> void:
	if not is_host:
		return
	_dx_tab()
	_dx_sync.rpc_id(multiplayer.get_remote_sender_id(), _dx_log)


@rpc("authority", "call_remote", "reliable")
func _dx_sync(list: Array) -> void:
	DxLib.net_replay(list)
