extends Node
## 局域网「在场」（2026-11-23）。用户原话：「我希望你做成完全联机，大厅，关卡匹配，都可以看到局域网内的玩家」。
## 以前只有进了副本房间、或者擂台配上之后才看得见别人；主城是各人一份，互相看不到。现在：
##   · 每台电脑从开机起就在局域网里广播自己（UDP 广播，谁也不当服务器、不用连接，开着游戏就互相看得见；有人退了三秒后自己消失）：
##     名字、境界、等级、人在哪（主城 / 灵田 / 试剑台 / 副本里）、位置朝向动作、状态（擂台排队中 / 对决中 / 闭关中）、所在副本房间的人数
##   · 主城里：同在主城（或同在灵田）的人直接显示出来（木偶用 remote_player.gd，当成队友——打不到、锁不到），头顶名牌带境界和状态；
##     左上角一行「局域网 · N 位道友在线」；有人上线飘一行字
##   · （原来入境页上还有一行「局域网道友」：2026-12-10 老入境页删了，跟着去掉；roster_text() 留给自检打印）
##   · 擂台上自己正在和某人对决时，对手由擂台那条连接的木偶来画，这边同名的那个不画（不然一个人两个影子）；别人看这两位则是在场木偶在打
## 副本里互相看见走的还是房间那套（net.gd），这里只管房间之外。
## 端口：24701 ~ 24703 里第一个绑得上的（同一台电脑开两个窗口时第二个绑下一个）；广播覆盖三个端口，回环给本机多开兜底。
## 网页版没有 UDP：这个节点在网页上什么也不做。
## 自检 / 演示模式（命令行带了别的参数，见 raid_profile.gd 的 test_mode）端口整体 +TEST_OFF：自动化测试的窗口和正在玩的人互相看不见、
## 不会配到一起（2026-11-23 出过一次：双开自检匹配副本时进了用户和同事正在玩的房间）。
## 故意不写 class_name、hub 不标类型。

const Remote := preload("res://scripts/remote_player.gd")
const Quality := preload("res://scripts/quality.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const LegacyNet := preload("res://scripts/net.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")

const TAG := "XXPRES1"
const PORTS: Array[int] = [24701, 24702, 24703]
const TEST_OFF := 100
const SEND_HZ := 10.0          # 主城 / 灵田每 100 毫秒同步一次，木偶的 150 毫秒外推可覆盖常规包间隔。
const SLOW_HZ := 1.0           # 在副本 / 试剑台里：别人只要知道我在哪
const STALE := 3.0             # 这么久没消息当他下线了
const NAME_MAX := 12
enum W { TOWN, FARM, HALL, LEVEL }
const WHERE_NAMES := ["主城", "灵田", "试剑台", "关卡"]      # 2026-12-10 木兰草原下线：第 4 项改叫「关卡」，具体哪张图看包末尾的地图 id（where_name）
## 2026-12-10：包末尾多带一项地图 id（net.map_id，在关卡里才有意义）→ 名单上写「涩谷」「旧金山」这些。老版本收到长包照样只读前 17 项
const MAP_NAMES := {"city": "涩谷", "sfgate": "旧金山", "tokyo_tower": "东京铁塔", "nyc": "纽约", "brawl": "斗法场", "tutor_basic": "教学场", "tutor_fajue": "教学场", "tutor_inherit": "教学场"}

var hub
var main: Node
var player: Player
var enabled := true
var token := 0
var peers := {}                # 令牌 -> 在场快照；有木偶时才生成名牌缓存，随快照过期回收。
var puppets := {}              # 令牌 -> Remote
var sent := 0                  # 自检用：发了 / 收了多少个包
var got := 0

var _in: PacketPeerUDP
var _out: PacketPeerUDP
var _port := 0
var _off := 0
## 2026-11-25 W5：自检 / 演示模式下默认「静默」——不广播自己、不飘「道友 X 上线了」（别的代理同时跑的自检都在 +100 端口上，
## 以前互相广播、主城里飘出一串假名字，还把主城的通知顶掉）。照样绑端口、照样收（hero_selftest 往自己端口塞包测木偶）。
## 在场双开自检 `--lan-test=…` 要互相看见，不静默
var quiet := false
var _send_t := 0.0
var _loopback_until_msec := 0  # 首端口用近期的有效回环包判断同机多开，沿用在场的三秒失效窗口。
var _known := {}               # 见过的令牌（上线提示只飘一次）
var _hello_cd := 0.0
var _ui: CanvasLayer
var _lab: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # 入境页 / 洞府开着时游戏是暂停的：照样要广播、要收
	# 大厅名单归同房 SDK，即便旧节点被误挂载也不能广播本机身份。
	if not LegacyNet.legacy_allowed() or OS.get_cmdline_user_args().has("--no-lan"):
		set_process(false)
		enabled = false
		return
	token = (randi() & 0x3fffffff) | 1
	_off = TEST_OFF if Profile.test_mode() else 0
	if Profile.test_mode():
		quiet = true
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--lan-test"):
				quiet = false
	_in = PacketPeerUDP.new()
	for p: int in PORTS:
		if _in.bind(p + _off) == OK:
			_port = p + _off
			break
	if _port == 0:
		_in = null
	_out = PacketPeerUDP.new()
	_out.set_broadcast_enabled(true)
	_ui = CanvasLayer.new()
	_ui.layer = 11
	add_child(_ui)
	_lab = Label.new()
	if hub != null and hub.get("font") != null:
		_lab.add_theme_font_override("font", hub.get("font") as Font)
	# 2026-12-08 晴空漫画风：局内深色斜签 + 左边一道青绿（在线 = 好消息色），白字（scripts/vivid/）
	_lab.add_theme_font_size_override("font_size", 19)
	_lab.add_theme_color_override("font_color", Color.WHITE)
	_lab.add_theme_stylebox_override("normal", VK.sbox({"fill": VK.GLASS, "skew": 0.16, "stripe": VK.TEAL, "stripe_w": 6.0,
			"shadow": Color(0, 0, 0, 0.25), "shadow_off": Vector2(4, 5), "margin_h": 18.0, "margin_v": 4.0}))
	_lab.anchor_top = 0.168          # 左上角玩家牌的下面（牌的高度跟着窗口高度走）
	_lab.anchor_bottom = 0.168
	_lab.offset_left = 26.0
	_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lab.visible = false
	_ui.add_child(_lab)


func _exit_tree() -> void:
	if _in != null:
		_in.close()
	if _out != null:
		_out.close()


func my_name() -> String:
	var mn: Variant = main.get("net") if main != null else null
	return str(mn.get("my_name")) if is_instance_valid(mn) else "道友"


func my_where() -> int:
	if hub != null and bool(hub.get("active")):
		return W.FARM if str(hub.get("area")) == "farm" else W.TOWN
	if main != null and main.get("level") != null:
		return W.LEVEL
	return W.HALL


## 我在关卡里时是哪张图（给包末尾那一项）；不在关卡里发空串
func _my_map(w: int) -> String:
	if w != W.LEVEL or main == null:
		return ""
	return str(main.get("_level_id"))


## 一个人在哪（名单上那几个字）：在关卡里且带了地图 id 就写图名，不然按 WHERE_NAMES
func where_name(p: Dictionary) -> String:
	var w := clampi(int(p.get("where", 0)), 0, W.LEVEL)
	var mp := str(p.get("map", ""))
	if w == W.LEVEL and mp != "":
		return str(MAP_NAMES.get(mp, WHERE_NAMES[w]))
	return WHERE_NAMES[w]


## 局域网里现在看得见几个人（不算自己）
func online() -> int:
	return peers.size()


func _process(dt: float) -> void:
	if not enabled or player == null or main == null:
		return
	var w := my_where()
	_send_t -= dt
	if _send_t <= 0.0:
		_send_t = 1.0 / (SEND_HZ if w == W.TOWN or w == W.FARM else SLOW_HZ)
		_send(w)
	_receive()
	for tk: int in peers.keys():
		var p: Dictionary = peers[tk]
		p["age"] = float(p["age"]) + dt
		if float(p["age"]) > STALE:
			peers.erase(tk)
	_update_puppets(w)
	_update_ui(dt, w)


# ---------- 收发 ----------

func _send(w: int) -> void:
	if _out == null or quiet:
		return
	var flags := 0
	var duel: Variant = hub.get("duel") if hub != null else null
	if is_instance_valid(duel):
		if bool(duel.call("queueing")):
			flags |= 1
		if bool(duel.call("busy")):
			flags |= 2
	if hub != null and bool(hub.get("meditating")):
		flags |= 4
	var room := 0
	var mn: Variant = main.get("net")
	if is_instance_valid(mn) and bool(mn.get("active")):
		room = (mn.get("players") as Dictionary).size()
	var rig: Variant = player.melee.rig
	# 2026-11-24（复核 combat-13 / gap-legacy-labels）：末尾多带两项 —— 英雄（"" = 英雄系统关着）和搜打撤段位。
	# 只往后加：老版本收到长包照样只读前 15 项；这边收到老版本的 15 项短包就当没英雄（照旧画默认模型、写境界 + 等级）
	# 2026-11-25 主干解耦：不再广播搜打撤段位（境界 / 等级本来就在包里）；段位那一位固定发 -1，包格式不变，搜打撤分支的包照样认
	var rank := -1
	var pkt := var_to_bytes([TAG, token, my_name().substr(0, NAME_MAX), player.realm_idx, int(Profile.cult(player.realm_idx)[0]), w, flags,
			player.global_position, player.visual.rotation.y, int(player.st), player.velocity, str(rig.last_name), int(rig.play_n),
			player.melee.hp, room, str(player.hero_id), rank, _my_map(w)])
	# 广播覆盖三个端口，别的电脑上的第二、第三个窗口也能收到。
	# Windows 本机无法依赖广播回送。未绑到首端口时先发回环，首端口收到后也会走回环。
	var send_loopback := _port != PORTS[0] + _off or Time.get_ticks_msec() < _loopback_until_msec
	for p: int in PORTS:
		_out.set_dest_address("255.255.255.255", p + _off)
		_out.put_packet(pkt)
		if send_loopback:
			_out.set_dest_address("127.0.0.1", p + _off)
			_out.put_packet(pkt)
	sent += 1


func _receive() -> void:
	if _in == null:
		return
	while _in.get_available_packet_count() > 0:
		var raw := _in.get_packet()
		if raw.size() < 16 or raw.size() > 1200:
			continue
		var v: Variant = bytes_to_var(raw)
		if typeof(v) != TYPE_ARRAY:
			continue
		var a: Array = v
		# 别人发来的东西一样样验过类型再用（局域网里什么包都可能撞到这个端口上）
		if a.size() < 15 or typeof(a[0]) != TYPE_STRING or str(a[0]) != TAG or typeof(a[1]) != TYPE_INT or int(a[1]) == token:
			continue
		if typeof(a[2]) != TYPE_STRING or typeof(a[3]) != TYPE_INT or typeof(a[4]) != TYPE_INT or typeof(a[5]) != TYPE_INT or typeof(a[6]) != TYPE_INT:
			continue
		if typeof(a[7]) != TYPE_VECTOR3 or typeof(a[8]) != TYPE_FLOAT or typeof(a[9]) != TYPE_INT or typeof(a[10]) != TYPE_VECTOR3:
			continue
		if typeof(a[11]) != TYPE_STRING or typeof(a[12]) != TYPE_INT or typeof(a[13]) != TYPE_FLOAT or typeof(a[14]) != TYPE_INT:
			continue
		var pos: Vector3 = a[7]
		var vel: Vector3 = a[10]
		if not pos.is_finite() or not vel.is_finite() or not is_finite(float(a[8])):
			continue
		got += 1
		var hid := ""
		if a.size() >= 16 and typeof(a[15]) == TYPE_STRING and HeroDefs.has(str(a[15])):
			hid = str(a[15])
		var rk := -1
		if a.size() >= 17 and typeof(a[16]) == TYPE_INT:
			rk = clampi(int(a[16]), 0, 99)
		# 只用校验通过的其他令牌刷新回环期限，自己的包和异机广播都不会维持回环。
		if _port == PORTS[0] + _off and _in.get_packet_ip() == "127.0.0.1":
			_loopback_until_msec = Time.get_ticks_msec() + int(STALE * 1000.0)
		var mp := ""
		if a.size() >= 18 and typeof(a[17]) == TYPE_STRING:
			mp = str(a[17]).substr(0, 24)
		var tk := int(a[1])
		var p := {"map": mp, "name": str(a[2]).substr(0, NAME_MAX), "realm": clampi(int(a[3]), 0, Realm.count() - 1), "lv": clampi(int(a[4]), 1, 999),
				"where": clampi(int(a[5]), 0, W.LEVEL), "flags": int(a[6]), "pos": pos, "yaw": float(a[8]), "st": int(a[9]),
				"vel": vel.limit_length(400.0), "pose": str(a[11]).substr(0, 24), "pose_n": int(a[12]), "hp": clampf(float(a[13]), 0.0, 100.0),
				"room": clampi(int(a[14]), 0, 99), "hero": hid, "rank": rk, "age": 0.0, "fresh": true}
		# 只在清洗后的名牌字段变化时丢弃缓存，走位包和重复包可以继续用原文字。
		var prev: Variant = peers.get(tk)
		if prev != null and prev.has("label") and prev["name"] == p["name"] and prev["hero"] == hid \
				and prev["realm"] == p["realm"] and prev["lv"] == p["lv"] and prev["flags"] == p["flags"]:
			p["label"] = prev["label"]
		peers[tk] = p


# ---------- 主城里的木偶 ----------

func _duel_rival() -> String:
	var duel: Variant = hub.get("duel") if hub != null else null
	if is_instance_valid(duel) and bool(duel.call("busy")) and str(duel.get("kind")) == "pvp":
		return str(duel.get("_rival_name"))
	return ""


func _status(p: Dictionary) -> String:
	var f := int(p["flags"])
	if (f & 2) != 0:
		return " · 擂台对决中"
	if (f & 1) != 0:
		return " · 寻找对手"
	if (f & 4) != 0:
		return " · 闭关中"
	return ""


func _update_puppets(w: int) -> void:
	var here := hub != null and bool(hub.get("active")) and (w == W.TOWN or w == W.FARM)
	var rival := _duel_rival() if here else ""
	# 排名只为显示服务，用最新网络位置比较，暂停的木偶也能重新排进来。
	var selected: Dictionary = {}
	if here:
		var now := Time.get_ticks_msec()
		var rank: Dictionary = get_meta(&"_puppet_rank") if has_meta(&"_puppet_rank") else {}
		if now >= int(rank.get("until", 0)) or w != int(rank.get("area", -1)) or rival != str(rank.get("rival", "")):
			var origin := player.global_position
			var distances: Dictionary = {}
			var ids: Array[int] = []
			for tk: int in peers:
				var p: Dictionary = peers[tk]
				if int(p["where"]) != w or str(p["name"]) == rival:
					continue
				var pos: Vector3 = p["pos"]
				distances[tk] = origin.distance_squared_to(pos)
				ids.append(tk)
			ids.sort_custom(func(a: int, b: int) -> bool:
				var da: float = distances[a]
				var db: float = distances[b]
				return a < b if da == db else da < db)
			# 只在原重排窗口内读显示名额，在线名单和擂台去重继续走原逻辑。
			for i in mini(int(Quality.value("puppets", 12)), ids.size()):
				selected[ids[i]] = true
			set_meta(&"_puppet_rank", {"until": now + 500, "area": w, "rival": rival, "selected": selected})
		else:
			selected = rank["selected"]
	elif has_meta(&"_puppet_rank"):
		remove_meta(&"_puppet_rank")
	for tk: int in puppets.keys():
		var p: Variant = peers.get(tk)
		var node: Variant = puppets[tk]
		if not here or p == null or int((p as Dictionary)["where"]) != w or str((p as Dictionary)["name"]) == rival:
			if is_instance_valid(node):
				(node as Node3D).hide()
				(node as Node).queue_free()
			puppets.erase(tk)
		elif not selected.has(tk) and is_instance_valid(node):
			var r: Remote = node
			if r.process_mode != Node.PROCESS_MODE_DISABLED:
				# 模型、皮肤和其他从木偶继承处理模式的子节点一起停，避免藏着仍然算动画。
				r.hide()
				r.process_mode = Node.PROCESS_MODE_DISABLED
				# 特效会从这组找最近的表演木偶，避免把它挂到位置已冻结的旧木偶上。
				r.remove_from_group("remote_players")
	if not here:
		return
	var can_build := true
	for tk: int in selected:
		var snapshot: Variant = peers.get(tk)
		if snapshot == null:
			continue
		var p: Dictionary = snapshot
		if int(p["where"]) != w or str(p["name"]) == rival:
			continue
		var rv: Variant = puppets.get(tk)
		var r: Remote = rv if is_instance_valid(rv) else null
		if r == null:
			# 已建木偶优先复用；只给入围者建模，每帧一名，避免进主城时集中建皮肤。
			if not can_build:
				continue
			can_build = false
			r = Remote.new()
			r.net = null
			r.peer_id = tk
			r.player = player
			r.realm_idx = int(p["realm"])
			hub.add_child(r)
			r.set_info({"name": str(p["name"]), "hero": str(p.get("hero", ""))}, true)       # 当成队友：不进索敌分组，打不到；模型 / 剑按他的英雄
			(r.get("_bar") as Node3D).visible = false        # 主城里不显示气血条
			puppets[tk] = r
			p["fresh"] = true
		elif str(r.get("hero_id")) != str(p.get("hero", "")):
			r.set_info({"name": str(p["name"]), "hero": str(p.get("hero", ""))}, true)       # 他在主城里换了英雄
		if r.process_mode == Node.PROCESS_MODE_DISABLED:
			# 隐藏时只收最新快照，重现时直接追上，避免从停下时的位置滑过来。
			r.global_position = p["pos"]
			r.visual.rotation.y = float(p["yaw"])
			r.process_mode = Node.PROCESS_MODE_INHERIT
			r.add_to_group("remote_players")
			p["fresh"] = true
			r.show()
		if bool(p["fresh"]):
			p["fresh"] = false
			r.push_state(p["pos"], float(p["yaw"]), int(p["st"]), int(p["realm"]), float(p["hp"]), str(p["pose"]), int(p["pose_n"]),
					int(p["lv"]), p["vel"], 0)
			# 木偶初建和境界、英雄更新会写默认名牌，因此处理完新快照再贴在场名牌。
			var tag: Label3D = r.get("_tag")
			if tag != null:
				if not p.has("label"):
					p["label"] = _label(p)
				var want: String = p["label"]
				if tag.text != want:
					tag.text = want
					tag.modulate = Color(0.93, 0.97, 0.9)


## 头顶名牌（2026-11-25 主干解耦）：名字 · 英雄 · 元婴期 第N层；老版本的包（没带英雄）不写英雄。收到的段位位不再读
func _label(p: Dictionary) -> String:
	var hid := str(p.get("hero", ""))
	var s := str(p["name"]) if hid == "" else "%s · %s" % [str(p["name"]), HeroDefs.hero_name(hid)]
	return "%s · %s%s" % [s, Remote.realm_tag(int(p["realm"]), int(p["lv"])), _status(p)]


## 名字叫 nm 的人现在有没有画出来（自检用）
func shown(nm: String) -> bool:
	for tk: int in puppets:
		if peers.has(tk) and str((peers[tk] as Dictionary)["name"]) == nm and is_instance_valid(puppets[tk]):
			return (puppets[tk] as Node3D).visible
	return false


func puppet_of(nm: String) -> Node3D:
	for tk: int in puppets:
		if peers.has(tk) and str((peers[tk] as Dictionary)["name"]) == nm and is_instance_valid(puppets[tk]):
			return puppets[tk]
	return null


# ---------- 界面 ----------

## 局域网里都有谁、各在哪（一行字，lan_selftest 打印用；没人返回空串）
func roster_text() -> String:
	if peers.is_empty():
		return ""
	var parts: Array[String] = []
	var keys := peers.keys()
	keys.sort()
	for tk: int in keys:
		var p: Dictionary = peers[tk]
		var w := int(p["where"])
		var s := "%s（%s" % [str(p["name"]), where_name(p)]
		if w == W.LEVEL and int(p["room"]) > 0:
			s += " · 房间 %d 人" % int(p["room"])
		s += "）"
		parts.append(s)
		if parts.size() >= 6:
			break
	var out := "局域网道友 %d 人：%s" % [peers.size(), " · ".join(parts)]
	if peers.size() > parts.size():
		out += " …"
	return out


func _update_ui(dt: float, w: int) -> void:
	var in_hub := hub != null and bool(hub.get("active"))
	var busy := in_hub and bool(hub.call("_busy"))
	_lab.visible = in_hub and not busy and not peers.is_empty()
	if _lab.visible:
		_lab.text = "局域网 · %d 位道友在线" % peers.size()
	# 有人上线：飘一行（只在主城里、只飘一次）
	_hello_cd -= dt
	for tk: int in peers:
		if not _known.has(tk):
			_known[tk] = true
			if in_hub and not busy and _hello_cd <= 0.0 and w == W.TOWN and not quiet:
				_hello_cd = 2.5
				hub.call("say", "道友 %s 上线了（局域网）" % str((peers[tk] as Dictionary)["name"]), 2.0)
	# （2026-12-10 老的入境页删了：原来往「组队人数」那一排下面插的「局域网道友」一行跟着去掉）
