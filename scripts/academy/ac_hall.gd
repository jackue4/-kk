extends "res://scripts/hub_hall.gd"
## 主城大厅 · 超能学院版（2026-12-11，用户：「将我的大厅改造一下，换成超能学院的风格，大厅集结玩家，有商店，公告，排行榜，超能传送门……
## 大厅整体风格要有超能学院二次元的感觉，加入一些赛博元素，大厅有早上-夜晚昼夜轮回」）。设计见 _tasks/academy/DESIGN.md。
##
## 接法：继承 hub_hall.gd（老主城的底座，2026-12-12 老主城删了只剩公共部分），对外的接口（set_active / spawn_point / return_point / ground / say / use / area / farm / duel / presence / planets …）全照旧，
## main.gd、擂台、灵田、局域网在场、教学、星球都不用知道换了大厅。换掉的只有：
##   · 样子：ac_campus.gd（整座学院的模型、走路用的高度表）+ ac_deco.gd（门里的光、招牌、路灯光斑）+ ac_daynight.gd（昼夜）
##   · 六座超能传送门（layout.GATES）：走进光面就进图（main.enter_from_gate）；斗法场那座接 brawl_entry 的一帧换场；回来落在门前
##   · 商店 / 仓库 / 公告 / 排行榜四个落点（campus.json 的 info.spots）；两块大屏（ac_board.gd）、两个界面（ac_notice_ui / ac_rank_ui）
##   · NPC 学生（ac_people.gd）、门口的信息牌和右上的时辰（ac_hud.gd）
## 擂台、灵田（连同门里的实时画面）、站着的地板、实心格这些在 hub_hall.gd。
## 故意不写 class_name：用 preload 引用。

const Campus := preload("res://scripts/academy/ac_campus.gd")
const Deco := preload("res://scripts/academy/ac_deco.gd")
const DayNight := preload("res://scripts/academy/ac_daynight.gd")
const AcPlanets := preload("res://scripts/academy/ac_planets.gd")
const AcBrawl := preload("res://scripts/brawl/brawl_entry.gd")     # 斗法场后台建场（门本身是 ac_campus 六座之一，进门走 enter_gate）
const AcPeople := preload("res://scripts/academy/ac_people.gd")
const AcHud := preload("res://scripts/academy/ac_hud.gd")
const AcBoard := preload("res://scripts/academy/ac_board.gd")
const AcWarp := preload("res://scripts/academy/ac_warp.gd")
const AcMeteors := preload("res://scripts/academy/ac_meteors.gd")
const AcRing := preload("res://scripts/academy/ac_arena_ring.gd")
const Remote := preload("res://scripts/remote_player.gd")
const SH_ARENA := preload("res://shaders/academy/ac_arena.gdshader")

const SPOT_R := 5.2               # 走到商店 / 公告这些点多近算到了
const GATE_NEAR := 15.0           # 离门多近：门亮起来、出信息牌
const EDGE_X := 98.0              # |x| 小于它：走学院自己的高度表；再往外是两侧擂台那两块（hub_hall 的 2 米格表）……
const EDGE_Z := 27.0              # ……擂台的岛只到 z = 26，再往南整幅都是学院的

var cel_own := true               # 告诉 cel_mode.gd：这儿的光照 / 环境我自己管（昼夜）
var campus: Node3D
var deco: Node3D
var daynight: Node3D
var people: Node3D
var hud_ac: Node
var board: Node
var warp: CanvasLayer
var brawl_gate: Node3D
var gate_busy := false            # 正在穿门（等换图）
var page: CanvasLayer = null      # 开着的公告 / 排行榜

var _spots: Dictionary = {}       # 落点名 → Vector2(x, z)
var _gate_inv: Array[Transform3D] = []
var _gate_xf: Array[Transform3D] = []
var _gate_prev := Vector3.ZERO
var _gate_cool := 0.0
var _ret_gate := -1               # 从哪座门走的：回来落在它前面
var _lock_txt: Array[String] = []
var _lock_t := 0.0
var _arena_mat: ShaderMaterial
var near_gate := -1               # 现在离得最近（且够近）的门


func _ready() -> void:
	_h.resize(N * N)
	_t.resize(N * N)
	_solid.resize(N * N)
	_h.fill(VOID)
	_g = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	_root = Node3D.new()
	_root.name = "Academy"
	add_child(_root)
	campus = Campus.new()
	campus.name = "Campus"
	_root.add_child(campus)
	campus.call("setup", mobile)
	deco = Deco.new()
	deco.name = "Deco"
	campus.add_child(deco)
	deco.call("setup", campus, mobile)
	var sp: Dictionary = campus.info["spots"]
	for k: String in sp:
		_spots[k] = Vector2(float(sp[k][0]), float(sp[k][1]))
	for d: Dictionary in campus.gates:
		var xf := Transform3D(Basis(Vector3.UP, float(d["yaw"])), Vector3(float(d["x"]), 0.0, float(d["z"])))
		_gate_xf.append(xf)
		_gate_inv.append(xf.affine_inverse())
		_lock_txt.append("")
	_layout()
	_build_arena_floor()
	var ring: Node3D = AcRing.new()
	ring.name = "ArenaRings"
	ring.set("hub", self)
	ring.set_meta("no_portal_copy", true)
	_root.add_child(ring)
	ring.call("setup", campus, mobile)
	planets = AcPlanets.new()
	planets.name = "Planets"
	planets.set("hub", self)
	planets.set("main", main)
	planets.set("player", player)
	planets.set("font", font)
	planets.set("mobile", mobile)
	planets.set_meta("no_portal_copy", true)
	_root.add_child(planets)
	brawl_gate = AcBrawl.new()
	brawl_gate.name = "BrawlEntry"          # main.brawl_swap_out 按这个名字找它
	brawl_gate.set("hub", self)
	brawl_gate.set("main", main)
	brawl_gate.set("player", player)
	brawl_gate.set_meta("no_portal_copy", true)
	_root.add_child(brawl_gate)
	_build_people()
	_build_env()
	_build_ui()
	_floor = StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(8.0, 2.0, 8.0)
	fcs.shape = fsh
	_floor.add_child(fcs)
	add_child(_floor)
	if not InputMap.has_action("hub_use"):
		InputMap.add_action("hub_use")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_T
		InputMap.action_add_event("hub_use", ev)
	# 灵田的两道门在这会儿照一份天光（农场永远是白天）
	daynight.set("fixed_hour", 10.0)
	daynight.call("apply_now")
	# 远程大厅不打开尚未接管的灵田、旧擂台和局域网广播。
	var local_development := not has_meta("server_room")
	if local_development:
		_build_farm()
	_free_hour()
	if local_development:
		duel = ArenaDuel.new()
		duel.name = "ArenaDuel"
		duel.hub = self
		duel.main = main
		duel.player = player
		duel.cam = cam
		duel.font = font
		duel.mobile = mobile
		add_child(duel)
		presence = LanPresence.new()
		presence.name = "LanPresence"
		presence.hub = self
		presence.main = main
		presence.player = player
		add_child(presence)
	board = AcBoard.new()
	board.name = "Boards"
	board.set("hub", self)
	board.set_meta("no_portal_copy", true)
	_root.add_child(board)
	hud_ac = AcHud.new()
	hud_ac.name = "AcHud"
	hud_ac.set("hub", self)
	_ui.add_child(hud_ac)
	warp = AcWarp.new()
	warp.name = "Warp"
	warp.set("hub", self)
	add_child(warp)
	set_active(false)


# ---------- 开关 ----------

func set_active(on: bool) -> void:
	super(on)
	if daynight != null:
		daynight.call("set_active", on)
	if on:
		_ret_gate = -1            # return_point / return_yaw 已经问过了（main._place_in_hub 先算好再开主城）
		_gate_prev = Vector3.INF
		_gate_cool = 0.6
		_lock_t = 0.0
	elif page != null and is_instance_valid(page):
		page.queue_free()
		page = null


func _build_env() -> void:
	daynight = DayNight.new()
	daynight.name = "DayNight"
	add_child(daynight)
	daynight.call("setup", mobile, campus)
	var mt: Node3D = AcMeteors.new()
	mt.name = "Meteors"
	mt.set("daynight", daynight)
	mt.set("hub", self)
	mt.set("mobile", mobile)
	mt.set_meta("no_portal_copy", true)
	_root.add_child(mt)
	_env = daynight.get("we")
	_sun = daynight.get("sun")


## 自检 / 截图：--ac-hour=19 把时辰钉住
func _free_hour() -> void:
	var h := -1.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ac-hour="):
			h = float(a.get_slice("=", 1))
	daynight.set("fixed_hour", h)
	daynight.call("apply_now")


func _apply_area() -> void:
	super()
	if daynight == null:
		return
	if area == "farm":
		daynight.set("fixed_hour", 10.0)
		daynight.call("apply_now")
	else:
		_free_hour()


func spawn_point() -> Vector3:
	if area == "farm" and farm != null:
		return farm.spawn_point()
	var s: Array = campus.data["spawn"]
	var p := Vector3(float(s[0]), float(s[1]) + 0.1, float(s[2]))
	if not OS.get_cmdline_user_args().has("--hub-shot"):
		p += Vector3(randf_range(-4.5, 4.5), 0.0, randf_range(-1.5, 3.0))      # 人多的时候别全叠在一个点上
	return p


## 回学院站哪：从哪座门走的就回到哪座门前（-2 = 斗法场）；别的（星球、教学场）= 迎宾台
func return_point(i: int) -> Vector3:
	var g := _ret_gate
	if i == -2:
		g = gate_index("brawl")
	if g < 0:
		return spawn_point()
	var p: Vector3 = _gate_xf[g] * Vector3(0.0 if OS.get_cmdline_user_args().has("--hub-shot") else randf_range(-3.0, 3.0), 0.0, 13.0)
	p.y = maxf(ground(p.x, p.z), 0.0) + 0.1
	return p


## 回来朝哪（main 在 return_point 后面问）：背对门、面朝广场
func return_yaw(i: int) -> float:
	var g := _ret_gate
	if i == -2:
		g = gate_index("brawl")
	if g < 0:
		return 0.0
	return float((campus.gates[g] as Dictionary)["yaw"]) + PI


## 从斗法场天上的天窗出来落在哪（brawl_level 问）：校门上空、面朝学院
func brawl_exit_at() -> Vector3:
	var s: Array = campus.data["spawn"]
	return Vector3(0.0, 24.0, float(s[2]) + 25.0)


func gate_index(id: String) -> int:
	for i in campus.gates.size():
		if str((campus.gates[i] as Dictionary)["id"]) == id:
			return i
	return -1


# ---------- 布局 / 地面 ----------

func _layout() -> void:
	# 学院那块：只要「有地」（高度问 ac_campus），擂台的那条石路才铺得过来
	for j in N:
		for i in N:
			var x := (float(i - HN) + 0.5) * CELL
			var z := (float(j - HN) + 0.5) * CELL
			if _campus_xz(x, z) and float(campus.call("ground_raw", x, z)) > -100.0:
				_put(i, j, T_PAVE, 0.0)
	Arena.layout(self)


func _campus_side(x: float, z: float) -> bool:
	return _campus_xz(x, z) and not (area == "farm" and farm != null)


func _campus_xz(x: float, z: float) -> bool:
	return absf(x) < EDGE_X or (z > EDGE_Z and absf(x) < 110.0)


func ground(x: float, z: float) -> float:
	if _campus_side(x, z):
		if not bool(campus.call("in_grid", x, z)):
			return -60.0
		var h := float(campus.call("ground", x, z))
		return -60.0 if h < -100.0 else h
	return super(x, z)


func _solid_at(x: float, z: float) -> float:
	if _campus_side(x, z):
		return float(campus.call("solid", x, z))
	var top: float = super(x, z)
	if area != "farm":
		# 擂台的玻璃护栏：八角形一圈，朝广场和朝南各留一个 12 米的口
		var s := 1.0 if x > 0.0 else -1.0
		var lx := x - s * Arena.CX
		var lz := z - Arena.CZ
		var oc := Arena.oct_d(lx, lz)
		if oc > 38.5 and oc < 39.5:
			var gap := (absf(lz) < Arena.STAIR_HALF and lx * s < 0.0) or (absf(lx) < Arena.STAIR_HALF and lz > 0.0)
			if not gap:
				top = maxf(top, Arena.H + 1.4)
	return top


func _walk_h(x: float, z: float, h0: float) -> float:
	if _campus_side(x, z):
		return h0                 # 学院的高度表本来就按四角插值，台阶是顺的
	return super(x, z, h0)


## 两座擂台的台面：一格一块方块（arena_floor.gd 能一格一格地碎），花纹在 ac_arena.gdshader 里
func _build_arena_floor() -> void:
	for j in N:
		for i in N:
			if int(_t[j * N + i]) != Arena.T_ARENA:
				continue
			var x0 := float(i - HN) * CELL
			var z0 := float(j - HN) * CELL
			var h := _h[j * N + i]
			_quad_ao(Vector3(x0, h, z0), Vector3(x0 + CELL, h, z0), Vector3(x0 + CELL, h, z0 + CELL), Vector3(x0, h, z0 + CELL),
					Color(0.86, 0.89, 0.95), 0.0, [1.0, 1.0, 1.0, 1.0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _g[0]
	arrays[Mesh.ARRAY_NORMAL] = _g[1]
	arrays[Mesh.ARRAY_COLOR] = _g[2]
	arrays[Mesh.ARRAY_INDEX] = _g[3]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "ArenaTop"
	mi.mesh = am
	_arena_mat = ShaderMaterial.new()
	_arena_mat.shader = SH_ARENA
	mi.material_override = _arena_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)
	campus.night_mats.append(_arena_mat)
	var fl: Node3D = Arena.ArenaFloor.new()
	fl.call("setup", self, Arena.H, Arena.CX, Arena.CZ, Arena.R_BREAK,
			func(_i: int, _j: int, _x: float, _z: float) -> Color: return Color(0.78, 0.83, 0.93))
	_root.add_child(fl)


func _build_people() -> void:
	people = AcPeople.new()
	people.name = "People"
	people.set("hub", self)
	people.set_meta("no_portal_copy", true)
	_root.add_child(people)


## 灵田：东南角的灵植温室拱门（门洞 8 × 7 米）
func _build_farm() -> void:
	farm = Farm.new()
	farm.name = "Farm"
	farm.font = font
	farm.mobile = mobile
	add_child(farm)
	farm.plots.say = say
	farm.plots.main = main
	var f: Array = campus.data["farm"]
	var yaw := float(f[2])
	var gate := Vector3(float(f[0]), 0.06, float(f[1]))
	var attrs: CameraAttributes = cam.cam.attributes if cam != null else null
	var k := 0.45 if mobile else 0.55
	var c: Dictionary = daynight.get("cur")
	var sl: Array = DayNight.sun_light(c["lit"], c["sh"], false)
	var se := float(sl[1])          # 门里的日光不投影子：用不带影子那套的亮度
	_portal_town = Portal.new()
	_portal_town.name = "FarmGatePortal"
	_portal_town.frame = Transform3D(Basis(Vector3.UP, yaw), gate)
	_portal_town.dest = Farm.gate_in()
	_portal_town.width = Farm.GATE_W
	_portal_town.height = Farm.GATE_H
	_portal_town.scale_k = k
	_portal_town.max_dist = 42.0
	_portal_town.sun_energy = se
	_portal_town.col_a = Color(0.45, 1.0, 0.72)
	_portal_town.col_b = Color(0.9, 1.0, 0.6)
	add_child(_portal_town)
	_portal_town.build([farm.root], _env.environment, _sun, attrs)
	_portal_farm = Portal.new()
	_portal_farm.name = "FarmBackPortal"
	_portal_farm.frame = Transform3D(Basis(Vector3.UP, PI), Farm.gate_in().origin)
	_portal_farm.dest = Transform3D(Basis(Vector3.UP, yaw + PI), gate)
	_portal_farm.width = Farm.GATE_W
	_portal_farm.height = Farm.GATE_H
	_portal_farm.scale_k = k
	_portal_farm.sun_energy = se
	_portal_farm.col_a = Color(0.5, 0.8, 1.0)
	_portal_farm.col_b = Color(1.0, 0.7, 0.9)
	add_child(_portal_farm)
	_portal_farm.build([_root], _env.environment, _sun, attrs)


# ---------- 说话（hub_hall 里的几句话换个叫法） ----------

func say(text: String, hold := 1.6) -> void:
	super(text.replace("城门", "校门").replace("回到主城", "回到学院"), hold)


# ---------- 走到哪能做什么 ----------

func _zone() -> String:
	if player == null:
		return ""
	var p := Vector2(player.global_position.x, player.global_position.z)
	if player.global_position.y > 6.0:
		return ""
	for k: String in _spots:
		if p.distance_to(_spots[k]) < SPOT_R:
			return k
	return ""


func use() -> void:
	if not active or _abode_open() or _busy() or page_open():
		return
	if area == "farm":
		farm.use(player.global_position)
		return
	match _zone():
		"store":
			open_abode(0)
		"shop":
			if not Unl.has("shop"):
				say("超能商店 · %s" % Unl.lock_text("shop"), 2.2)
				return
			open_abode(1)
		"notice":
			open_page("notice")
		"rank":
			open_page("rank")


func page_open() -> bool:
	return page != null and is_instance_valid(page)


## 公告 / 排行榜的界面（游戏暂停，关掉恢复）
func open_page(kind: String) -> void:
	if page_open() or _abode_open() or _busy():
		return
	Input.action_release("move_forward")
	var scr: GDScript = load("res://scripts/academy/ac_notice_ui.gd" if kind == "notice" else "res://scripts/academy/ac_rank_ui.gd")
	page = scr.new()
	page.set("hub", self)
	add_child(page)
	_use_btn.visible = false


# ---------- 每帧 ----------

const USE_TXT := {"store": "仓 库", "shop": "超能商店", "notice": "看公告", "rank": "看排行"}

func _process(dt: float) -> void:
	if player == null:
		return
	if farm != null and area == "farm":
		farm.tick(dt)
	_check_portals()
	if area == "farm":
		var fb := _busy() or _abode_open()
		farm.plots.blocked = fb
		var ft := "" if fb else farm.use_text(player.global_position)
		_use_btn.visible = ft != "" and (main == null or main.get("touch") == null)
		if ft != "":
			_use_btn.text = ft
		_ui.visible = not _busy()
		return
	var busy := _busy()
	_ui.visible = not busy
	if _later_txt != "" and not busy and player.process_mode != Node.PROCESS_MODE_DISABLED:
		_later_t -= dt
		if _later_t <= 0.0:
			say(_later_txt, _later_hold)
			_later_txt = ""
	var z := "" if busy or page_open() or gate_busy else _zone()
	_zone_was = z
	_use_what = str(USE_TXT.get(z, ""))
	_use_btn.visible = _use_what != ""
	if _use_what != "":
		_use_btn.text = _use_what
	_gates_tick(dt)
	_scene_lines()


## 描线（桌面三渲二的后处理）：主角 / 怪照旧描，学院的楼也描一层淡淡的远近线（同涩谷）
func _scene_lines() -> void:
	var cm: Variant = main.get("cel_mode") if main != null else null
	if cm == null or not is_instance_valid(cm):
		return
	(cm as Node).set("scene_lines", 0.0)


# ---------- 六座超能传送门 ----------

## 这座门进得去吗：能进返回 ""，不能返回一句提示
func gate_lock(i: int) -> String:
	if OS.get_cmdline_user_args().has("--ac-nolock"):      # 自检：六座门都走一遍，不管境界
		return ""
	var id := str((campus.gates[i] as Dictionary)["id"])
	if main == null:
		return ""
	# 地图允许进门后再下载，只有正在准备或这个版本没带才挡住。
	var pack_why := str(main.call("level_pack_lock", id))
	return pack_why if pack_why != "" else str(main.call("hard_level_lock", id))


func _gates_tick(dt: float) -> void:
	_gate_cool -= dt
	_lock_t -= dt
	if _lock_t <= 0.0:
		_lock_t = 1.0
		for i in _lock_txt.size():
			_lock_txt[i] = gate_lock(i)
	var p := player.global_position
	var best := -1
	var bd := GATE_NEAR
	for i in _gate_xf.size():
		var o: Vector3 = _gate_xf[i].origin
		var d := Vector2(p.x - o.x, p.z - o.z).length()
		var near := d < GATE_NEAR and absf(p.y - 2.0) < 14.0
		deco.call("set_gate", i, 1.0 if near else 0.0, 1.0 if _lock_txt[i] != "" else 0.0)
		if near and d < bd:
			bd = d
			best = i
	near_gate = best
	if _gate_prev == Vector3.INF or p.distance_to(_gate_prev) > 12.0:
		_gate_prev = p
		return
	var a := _gate_prev
	_gate_prev = p
	if gate_busy or a.is_equal_approx(p):
		return
	var gd: Dictionary = campus.data["gate"]
	var ri := float(gd["ri"]) + 0.3
	var cy := float(gd["c"])
	for i in _gate_xf.size():
		var la: Vector3 = _gate_inv[i] * a
		var lb: Vector3 = _gate_inv[i] * p
		if (la.z > 0.3) == (lb.z > 0.3):
			continue
		var t := (la.z - 0.3) / (la.z - lb.z)
		var hit := la.lerp(lb, t)
		if Vector2(hit.x, hit.y + 0.9 - cy).length() < ri:
			var sd := signf(la.z - 0.3)
			if _gate_cool > 0.0:
				_bounce(i, sd)          # 刚被退回来又往里顶：照样挡住，不再说一遍
			else:
				enter_gate(i, sd)
			return


## 没进成：挡在门前
func _bounce(i: int, side: float) -> void:
	var l: Vector3 = _gate_inv[i] * player.global_position
	var q: Vector3 = _gate_xf[i] * Vector3(l.x, l.y, 0.3 + side * 0.7)
	player.global_position = q
	player.velocity = Vector3.ZERO
	_last_xz = Vector2(q.x, q.z)
	_prev_p = q
	_gate_prev = q
	_gate_cool = 1.2


func enter_gate(i: int, side := 1.0) -> void:
	if gate_busy or main == null:
		return
	var lu: Node = main.get("level_ui")
	if bool(main.get("_switching")) or main.get("level") != null or _busy() or duel_busy() or _abode_open() or page_open() or player.dead \
			or (lu != null and bool(lu.call("is_open"))):
		_bounce(i, side)
		return
	var g: Dictionary = campus.gates[i]
	var id := str(g["id"])
	var why := gate_lock(i)
	if why != "":
		say(why, 2.6)
		Sfx.play("hub_gate_locked", -5.0)
		_bounce(i, side)
		return
	gate_busy = true
	_ret_gate = i
	deco.call("burst", i)
	Sfx.play("hub_gate_enter", -4.0)
	player.velocity = Vector3.ZERO
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await warp.call("cover", g, i)
	var ok := false
	if id == "brawl":
		# 斗法场走它自己的一帧换场（main.brawl_swap_in，场子由 brawl_gate 在后台慢慢建好）；那行「群修汇聚 n / 36」写到转场的字上
		ok = bool(await main.call("brawl_swap_in", warp.get("src")))
	else:
		ok = bool(main.call("enter_from_gate", id))
	if not ok or id == "test":
		player.process_mode = Node.PROCESS_MODE_INHERIT      # 关卡那条路 main 自己会放开，试炼模拟舱不会
	if not ok:
		_ret_gate = -1
		_bounce(i, side)
	await warp.call("reveal", ok)
	# 入口返回成功仅代表开始下载，异步失败时还要把玩家退到门外才能再次操作。
	if ok and id in ["tokyo_tower", "nyc", "sfgate"] and main.get("level") == null and not bool(main.get("_switching")):
		_ret_gate = -1
		player.process_mode = Node.PROCESS_MODE_INHERIT
		_bounce(i, side)
	gate_busy = false


## 某张图里现在有几位局域网的玩家（门口的信息牌）
func online_in(id: String) -> int:
	if presence == null:
		return 0
	var n := 0
	for tk: int in presence.peers:
		var p: Dictionary = presence.peers[tk]
		if str(p.get("map", "")) == id:
			n += 1
	return n


# ---------- 场景外的虚化：学院不要（天际线是景，糊了就脏） ----------

func scene_bounds() -> Array:
	if area == "farm":
		return super()
	return [Vector3.ZERO, 6000.0, 1000.0]


# ---------- 自检 ----------

## `-- --hub-shot [--touch] [--ac-hour=19]`：定妆图 + 走一遍（落点按钮、公告 / 排行、实心、掉落、六座门）。农场 / 星球 / 擂台 / 局域网 / 三渲二那几个分支转给 hub_hall.selftest
func selftest() -> void:
	for f: String in ["--farm-shot", "--farm-plant", "--planet-test", "--arena-duel", "--cel-hub"]:
		if OS.get_cmdline_user_args().has(f):
			await super()
			return
	for la: String in OS.get_cmdline_user_args():
		if la.begins_with("--lan-test="):
			await super()
			return
	await (load("res://scripts/academy/ac_selftest.gd") as GDScript).call("run", self)
