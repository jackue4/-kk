extends Node3D
## 主城大厅的底座（2026-11-20 起的老主城脚本；2026-12-12 起只剩学院大厅 scripts/academy/ac_hall.gd 继承的这部分）。
## 2026-12-12 用户定「地图只用最新的」：老主城（浮岛、北墙、商店 / 仓库楼、修炼场、全景天空盒、花瓣、路人网格、`--old-hub` 开关）连代码删了，
## 大厅的样子、昼夜、落点、六座传送门都在 ac_hall.gd。这里留下学院大厅还在用的公共部分：
##   · 开关（set_active）、PF-10c 关大厅时停透视门
##   · 两米一格的高度表 / 实心格（_h / _t / _solid）：学院那块铺成「有地」，两侧擂台那两块（hub_arena.layout）走这张表；
##     ground / _solid_at / _walk_h、脚下跟着走的地板（_physics_process：撞实心格退回、台阶缓坡、掉出去送回出生点）
##   · 擂台台面网格的数组 _g（ac_hall._build_arena_floor 往里拼，arena_floor.gd 按它找格子）
##   · 底部操作按钮、飘字（say）、洞府（仓库 / 商店）、离线闭关结算、结婴演出时让开
##   · 灵田农场（hub_farm.gd）和两道透视门（hub_portal.gd）：area 说明人在哪边，穿门、开关两边
##   · 擂台对决（arena_duel.gd）、局域网在场（lan_presence.gd）的挂点；星球组 planets（ac_planets.gd）
##   · 自检分流（--farm-shot / --farm-plant / --lan-test / --planet-test / --arena-duel / --cel-hub）和农场自检
## 和 main.gd 的关系：主城和测试大厅（test_hall.gd）不会同时开着——set_active() 开关自己，main.gd 负责关另一边。
## 故意不写 class_name：用 preload 引用。

const Profile := preload("res://scripts/raid_profile.gd")
const Unl := preload("res://scripts/unlocks.gd")      # 2026-12-02 按等级开放：商店（ac_hall.use 问 Unl.has("shop")）
const Prog := preload("res://scripts/progression.gd")
const Items := preload("res://scripts/raid_items.gd")
const YuanCine := preload("res://scripts/yuanying_cine.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Farm := preload("res://scripts/hub_farm.gd")
const Portal := preload("res://scripts/hub_portal.gd")
const Planets := preload("res://scripts/hub_planets.gd")  # 2026-11-26 头顶的星球（学院用子类 ac_planets.gd）
const Arena := preload("res://scripts/hub_arena.gd")      # 2026-11-23 两侧的擂台
const ArenaDuel := preload("res://scripts/arena_duel.gd")   # 2026-11-23 擂台对决：站上擂台匹配 1v1（真人 / AI 陪练）
const LanPresence := preload("res://scripts/lan_presence.gd")   # 2026-11-23 局域网在场：主城里看得见局域网里的其他玩家
const CS := preload("res://scripts/combat_stats.gd")      # 2026-11-23 突破后飘「战力 A → B」

const CELL := 2.0
const N := 208                 # 2026-12-11 学院大厅放大、擂台外移 28 米：180 → 208（416 米见方）；以前： 一边多少格（360 米见方；2026-11-23 两侧加了擂台，原来 92 格；同日擂台放大到 80 米，152 → 180）
const HN := 104
const VOID := -999.0
const STEP_UP := 1.1           # 这么高以内直接迈上去（石阶半米一级）
const T_PAVE := 2              # 学院那块（ac_hall._layout 铺的「有地」）

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var main: Node = null          # main.gd（开洞府界面要用它的 hud / level_ui）
var active := false

var _h := PackedFloat32Array()
var _t := PackedByteArray()
var _solid := PackedFloat32Array()      # 实心格的顶面高度（0 = 不是）
var _g: Array = []                      # 擂台台面：[顶点, 法线, 顶点色, 索引]（ac_hall._build_arena_floor 拼；arena_floor.gd 按顶点位置找格子）
var _root: Node3D                       # 所有看得见的东西（开关时整体显隐）
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _floor: StaticBody3D
var _last_xz := Vector2.ZERO
# 界面
var _ui: CanvasLayer
var _use_btn: Button
var _use_what := ""
var _toast: Label
var _toast_tw: Tween                    # 上一句的淡出：新说一句先停掉它（不然上一句的淡出会提前把这句抹掉）
# 打坐
var meditating := false                 # 2026-12-04 打坐删了，恒为 false（别处还在读）
# 2026-11-20 数值框架：离线闭关
var _boot_settled := false              # 开机后第一次进主城时结算过离线了
var _paused_at := -1.0                  # 手机切到后台的那一刻（unix 秒）
var _later_txt := ""                    # 等演出 / 开机黑幕过去再飘的一行字
var _later_hold := 1.6
var _later_t := 0.0
var _zone_was := ""
# 2026-11-21 灵田农场
var farm: Farm
var area := "town"                      # town 主城 / farm 农场
var _portal_town: Portal                # 主城这道门（门里是农场）
var _portal_farm: Portal                # 农场南门（门里是主城）
var _prev_p := Vector3.ZERO
var _veil: ColorRect
var _primed := false
var duel: ArenaDuel                      # 擂台对决（arena_duel.gd）
var presence: LanPresence               # 局域网在场（lan_presence.gd）
var planets: Node3D                     # 2026-11-26 头顶的星球（ac_planets.gd）
var pf10c_keep_sky := false             # PF-10c（M-12）：main 进斗法场前设（天窗里画的是主城）：这次关主城不停透视门；开主城时清掉
var _pf10c_parked := false
var _pf10c_opened := false             # 开过一次了（_ready 末尾那次 set_active(false) 不停：马上就要开）


func _exit_tree() -> void:
	if _env != null and _env.get_parent() == null:
		_env.free()
	if _sun != null and _sun.get_parent() == null:
		_sun.free()


# ---------- 开关 ----------

## 开 / 关主城（main.gd 调：开机、从关卡回来 → 开；进关卡、去测试大厅 → 关）
func set_active(on: bool) -> void:
	if not on and duel != null:
		duel.abort()          # 离开主城：排着的队 / 打着的对决立刻收掉
	active = on
	if planets != null:
		planets.call("on_hub_active", on)
	area = "town"                 # 开 / 关主城都回到主城这边（进关卡、从关卡回来都是在主城）
	_root.visible = on
	_apply_area()
	_ui.visible = on
	set_process(on)
	set_physics_process(on)
	_floor.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	(_floor.get_child(0) as CollisionShape3D).disabled = not on
	# 天空和日光：同一时刻场景里只能有一套（测试大厅、关卡各有各的）
	if on:
		_pf10c_park(false)
		pf10c_keep_sky = false
		_pf10c_opened = true
		if _env.get_parent() == null:
			add_child(_env)
		if _sun.get_parent() == null:
			add_child(_sun)
		if cam != null:
			cam.floor_fn = ground
			cam.set("occl_fn", _cam_block_h)     # 2026-11-21 QA BUG-02：镜头遮挡要算上楼 / 墙 / 石栏的实心格
			cam.focus = null
		if player != null:
			player.ground_ref = 0.0
			_last_xz = Vector2(player.global_position.x, player.global_position.z)
		# 2026-11-20 数值框架：开机后第一次进主城，结算上次关游戏以来的离线闭关（2026-11-25 主干解耦恢复）
		if not _boot_settled:
			_boot_settled = true
			_settle_offline(Profile.take_boot_seen())
	else:
		if _env.get_parent() == self:
			remove_child(_env)
		if _sun.get_parent() == self:
			remove_child(_sun)
		if cam != null and cam.floor_fn == Callable(self, "ground"):
			cam.floor_fn = Callable()
		if cam != null and cam.get("occl_fn") == Callable(self, "_cam_block_h"):
			cam.set("occl_fn", Callable())
		if not pf10c_keep_sky and _pf10c_opened:
			_pf10c_park(true)


## PF-10c（M-12）：主城关掉（进关卡 / 试剑台）时两道透视门的副本视口停画并缩到最小，回主城再放开。
## 进斗法场不停（pf10c_keep_sky：斗法场天窗里画的就是主城）。--pf10c-baseline 走旧路（一直画着）
## （原来还摘老主城全景天空的两张图；2026-12-12 老主城删了，学院的天空是程序天空，没有图可摘）
func _pf10c_park(on: bool) -> void:
	if on == _pf10c_parked or OS.get_cmdline_user_args().has("--pf10c-baseline"):
		return
	_pf10c_parked = on
	for p: Node in [_portal_town, _portal_farm]:
		if p != null and is_instance_valid(p) and p.has_method("park"):
			p.call("park", on)


## 擂台对决进行中（入场 / 对决 / 结算）：这时主角陨落归 arena_duel.gd 管（main.gd 的 _on_player_dead 问这个，不再把人送回出生点）
func duel_busy() -> bool:
	return duel != null and duel.busy()


## 出生点：主城这边由学院大厅（ac_hall.gd）重写；这里只管灵田
func spawn_point() -> Vector3:
	if area == "farm" and farm != null:
		return farm.spawn_point()
	return Vector3(0.0, 0.1, 0.0)


# ---------- 两米一格的高度表 ----------

func _ci(x: float) -> int:
	return int(floorf(x / CELL)) + HN


func _in(i: int, j: int) -> bool:
	return i >= 0 and i < N and j >= 0 and j < N


func _put(i: int, j: int, type: int, h: float) -> void:
	if _in(i, j):
		_h[j * N + i] = h
		_t[j * N + i] = type


func _rect(x0: float, z0: float, x1: float, z1: float, type: int, h: float, only_land := true) -> void:
	for j in range(_ci(z0), _ci(z1 - 0.01) + 1):
		for i in range(_ci(x0), _ci(x1 - 0.01) + 1):
			if _in(i, j) and (not only_land or _h[j * N + i] > VOID + 1.0):
				_put(i, j, type, h)


func _block(x0: float, z0: float, x1: float, z1: float, top: float) -> void:
	for j in range(_ci(z0), _ci(z1 - 0.01) + 1):
		for i in range(_ci(x0), _ci(x1 - 0.01) + 1):
			if _in(i, j):
				_solid[j * N + i] = maxf(_solid[j * N + i], top)


static func _hash(i: int, j: int) -> float:
	var n := (i * 374761393 + j * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0


## 顶面的方片（往 _g 里拼），四个角各乘一个暗角系数；对角线挑暗角更对称的那条切（不然明暗沿对角线折一道）
func _quad_ao(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, c: Color, em: float, ao: Array) -> void:
	var v: PackedVector3Array = _g[0]
	var nr: PackedVector3Array = _g[1]
	var cl: PackedColorArray = _g[2]
	var ix: PackedInt32Array = _g[3]
	var b := v.size()
	v.append_array(PackedVector3Array([p0, p1, p2, p3]))
	for k in 4:
		var a := float(ao[k])
		nr.append(Vector3.UP)
		# 暗角往冷紫偏一点（红绿压得比蓝多），不是纯压黑
		cl.append(Color(minf(c.r * a, 1.0), minf(c.g * lerpf(a, 1.0, 0.06), 1.0), minf(c.b * lerpf(a, 1.0, 0.22), 1.0), em))
	if absf(float(ao[0]) - float(ao[2])) <= absf(float(ao[1]) - float(ao[3])):
		ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	else:
		ix.append_array([b, b + 1, b + 3, b + 1, b + 2, b + 3])
	_g[0] = v
	_g[1] = nr
	_g[2] = cl
	_g[3] = ix


# ---------- 地面高度和脚下的地板 ----------

## (x, z) 的地面高度（镜头、主角都问它；不算实心格）。表外 / 没地返回很低的数（掉下去）。学院那块由 ac_hall 重写成问 ac_campus
func ground(x: float, z: float) -> float:
	if area == "farm" and farm != null:
		return farm.ground(x, z)
	var i := _ci(x)
	var j := _ci(z)
	if not _in(i, j):
		return -60.0
	var h := _h[j * N + i]
	if h < VOID + 1.0:
		return -60.0
	return h


func _solid_at(x: float, z: float) -> float:
	if area == "farm" and farm != null:
		return farm.solid_at(x, z)
	var i := _ci(x)
	var j := _ci(z)
	return _solid[j * N + i] if _in(i, j) else 0.0


## 镜头遮挡用（camera_rig.gd 的 occl_fn，2026-11-21 QA BUG-02）：这一格挡镜头的最高处 = 地面和实心格里高的那个
func _cam_block_h(x: float, z: float) -> float:
	return maxf(ground(x, z), _solid_at(x, z))


func _floor_h(x: float, z: float) -> float:
	return ground(x, z)


## 带台阶缓坡的行走高度：邻格比这一格高、又迈得上去的，靠近那条边的最后一段按平滑曲线抬上去
func _walk_h(x: float, z: float, h0: float) -> float:
	var fx := fposmod(x, CELL)
	var fz := fposmod(z, CELL)
	var best := h0
	var ex: Array = [[fx, -1.0], [CELL - fx, 1.0]]
	var ez: Array = [[fz, -1.0], [CELL - fz, 1.0]]
	for a: Array in ex:
		if float(a[0]) < 1.2:
			best = maxf(best, _ramp(x + float(a[1]) * (float(a[0]) + 0.05), z, float(a[0]), h0))
	for b: Array in ez:
		if float(b[0]) < 1.2:
			best = maxf(best, _ramp(x, z + float(b[1]) * (float(b[0]) + 0.05), float(b[0]), h0))
	for a: Array in ex:
		for b: Array in ez:
			var d := Vector2(float(a[0]), float(b[0])).length()
			if d < 1.2:
				best = maxf(best, _ramp(x + float(a[1]) * (float(a[0]) + 0.05), z + float(b[1]) * (float(b[0]) + 0.05), d, h0))
	return best


func _ramp(nx: float, nz: float, d: float, h0: float) -> float:
	if _solid_at(nx, nz) > 0.0:
		return h0
	var up := _floor_h(nx, nz) - h0
	if up < 0.05 or up > STEP_UP:
		return h0
	var w := clampf(0.55 + 0.4 * up, 0.55, 1.2)
	if d >= w:
		return h0
	var t := 1.0 - d / w
	return h0 + up * t * t * (3.0 - 2.0 * t)


func _physics_process(_dt: float) -> void:
	if player == null or not active:
		return
	var p := player.global_position
	# 实心格（楼、墙、石栏、箱子）：人比它矮就进不去，退回上一步的位置；飞得比它高可以落在顶上
	var sh := _solid_at(p.x, p.z)
	var h := _floor_h(p.x, p.z)
	if sh > 0.0:
		if p.y < sh - 0.35:
			player.global_position.x = _last_xz.x
			player.global_position.z = _last_xz.y
			p = player.global_position
			h = _floor_h(p.x, p.z)
			var sh2 := _solid_at(p.x, p.z)
			if sh2 > 0.0 and p.y >= sh2 - 0.35:
				h = maxf(h, sh2)
		else:
			h = maxf(h, sh)
	elif player.st == Player.St.GROUND and h > -50.0:
		h = _walk_h(p.x, p.z, h)
	if player.st == Player.St.GROUND:
		var rise := h - p.y
		if rise > STEP_UP:
			# 比一步高的坎（石台的侧壁）：走不上去，退回
			player.global_position.x = _last_xz.x
			player.global_position.z = _last_xz.y
			p = player.global_position
			h = maxf(_floor_h(p.x, p.z), p.y - 0.01) if _floor_h(p.x, p.z) - p.y > STEP_UP else _floor_h(p.x, p.z)
		elif rise > 0.02:
			player.global_position.y = h
			if player.velocity.y < 0.0:
				player.velocity.y = 0.0
		elif rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6):
			player.global_position.y = h
	p = player.global_position
	_last_xz = Vector2(p.x, p.z)
	_floor.global_position = Vector3(p.x, h - 1.0, p.z)
	if p.y < h - 0.05 and h > -50.0:
		player.global_position.y = h
		if player.velocity.y < 0.0:
			player.velocity.y = 0.0
	# 掉出去：送回出生点
	if p.y < -26.0:
		if player.fruit != null:
			player.fruit.call("end", "respawn")      # 化龙果实：掉下去送回入口不清冷却
		player.force_ground(true)
		player.global_position = spawn_point()
		player.velocity = Vector3.ZERO
		_last_xz = Vector2(player.global_position.x, player.global_position.z)
		_prev_p = player.global_position
		say("一脚踏空，被云气送回了城门" if area == "town" else "一脚踏空，被云气送回了农场南门")


# ---------- 界面 ----------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 20
	# 底部正中的操作按钮：走到仓库 / 商店这些落点跟前才出现
	# 2026-12-08 晴空漫画风：亮粉主按钮（斜切立体块 + 箭头 + 隔一会儿扫光，scripts/vivid/vk_button.gd），出现时弹一下
	_use_btn = (load("res://scripts/vivid/vk_button.gd") as GDScript).call("make", "", 250.0, 66.0, "pink", 27)
	_use_btn.set("arrow", true)
	_use_btn.set("shine", true)
	_use_btn.pivot_offset = Vector2(125.0, 33.0)
	_use_btn.visibility_changed.connect(func() -> void:
		if _use_btn.visible:
			_use_btn.scale = Vector2(0.7, 0.7)
			_use_btn.create_tween().tween_property(_use_btn, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	_use_btn.anchor_left = 0.5
	_use_btn.anchor_right = 0.5
	_use_btn.anchor_top = 1.0
	_use_btn.anchor_bottom = 1.0
	_use_btn.offset_left = -125.0
	_use_btn.offset_right = 125.0
	_use_btn.offset_top = -178.0
	_use_btn.offset_bottom = -112.0
	_use_btn.visible = false
	_use_btn.pressed.connect(use)
	_ui.add_child(_use_btn)
	# 一行提示（没开的门、掉下去了）
	_toast = Label.new()
	_toast.theme = th
	# 2026-12-08 晴空漫画风：墨色斜签 + 左边一道黄绿 + 白字，弹出来（scripts/vivid/）
	_toast.add_theme_font_size_override("font_size", 25)
	_toast.add_theme_color_override("font_color", Color.WHITE)
	_toast.add_theme_stylebox_override("normal", (load("res://scripts/vivid/vk.gd") as GDScript).call("sbox",
			{"fill": Color(0.086, 0.1, 0.15, 0.92), "skew": 0.13, "stripe": Color("d4f53c"), "stripe_w": 8.0, "shadow": Color(0, 0, 0, 0.3), "shadow_off": Vector2(5, 6),
			"margin_h": 30.0, "margin_v": 9.0}))
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.3
	_toast.anchor_bottom = 0.3
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	_ui.add_child(_toast)
	# 穿过农场门的那一下：一层很淡的粉色薄纱，零点几秒散掉（不是黑白闪屏）
	_veil = ColorRect.new()
	_veil.color = Color(1.0, 0.88, 0.95, 0.0)
	_veil.anchor_right = 1.0
	_veil.anchor_bottom = 1.0
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_veil)


## 屏幕中间偏上飘一行字（hold：停多久再淡出）
func say(text: String, hold := 1.6) -> void:
	_toast.text = text
	_toast.reset_size()
	_toast.offset_left = -_toast.size.x * 0.5
	_toast.offset_right = _toast.size.x * 0.5
	_toast.pivot_offset = _toast.size * 0.5
	_toast.modulate.a = 1.0
	_toast.scale = Vector2(0.86, 0.86)
	if _toast_tw != null and _toast_tw.is_valid():
		_toast_tw.kill()
	var tw := _toast.create_tween()
	_toast_tw = tw
	tw.tween_property(_toast, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)


## 2026-11-20 数值框架：等结婴演出、开机黑幕都过去了再飘（演出时主城界面是藏着的，直接 say 看不到）
func _later(text: String, hold := 1.6) -> void:
	_later_txt = text
	_later_hold = hold
	_later_t = 0.9


## 按下操作按钮（或键盘 T）：学院大厅（ac_hall.gd）重写（仓库 / 商店 / 公告 / 排行、灵田里转给 farm）
func use() -> void:
	pass


## 打开洞府界面（abode_ui.gd）：0 储物（仓库）/ 1 坊市。
## 走 hud.gd 右上角洞府按钮的同一条路（level_select.gd 的 open_abode：开着的时候游戏暂停，关掉恢复），只是直接翻到指定的那一页
func open_abode(tab: int) -> void:
	if main == null or _abode_open() or _busy():
		return
	var hud: Variant = main.get("hud")
	if not is_instance_valid(hud):
		return
	Input.action_release("move_forward")
	hud.call("_open_abode")
	var ab: Variant = _abode_node()
	if is_instance_valid(ab):
		ab.call("_set_tab", tab)
		_use_btn.visible = false


func _abode_node() -> Variant:
	var ui: Variant = main.get("level_ui") if main != null else null
	return ui.get("_abode") if is_instance_valid(ui) else null


func _abode_open() -> bool:
	return is_instance_valid(_abode_node())


func _unhandled_input(e: InputEvent) -> void:
	if active and not _busy() and e.is_action_pressed("hub_use") and not e.is_echo():
		use()


## 2026-11-20 数值框架：手机切后台 / 切回前台（离开的这段按离线闭关结算），关窗口时记一下最后在线。
## 只在主城里做：局内不存档（局内的东西在结算时才写），也不给离线收益
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_paused_at = Time.get_unix_time_from_system()
			if active:
				Profile.save()        # save 会记下 seen：后台里被系统杀掉，下次开机也按这一刻算
		NOTIFICATION_APPLICATION_RESUMED:
			if _paused_at > 0.0 and active:
				_settle_offline(_paused_at)
			_paused_at = -1.0
		NOTIFICATION_WM_CLOSE_REQUEST:
			if active:
				Profile.save()


# ---------- 修为 ----------

## 主城里算战力（存档里的境界 / 等级 + 佩戴的法宝）。学院排行榜（ac_data.gd）也问它
func _power_now() -> float:
	var r := Profile.realm()
	return CS.power(r, int(Profile.cult(r)[0]), Items.fx_total(Profile.gear()))


## 2026-12-10 修为满了自动突破（取代渡劫）：存档里的境界已经升了，主角跟上（自带升阶特效 / 题字；到元婴放结婴演出），
## 飘一行「突破至 X　战力 A → B」（等演出过去再飘）
func _sync_realm(pw0: float) -> void:
	var to := Profile.realm()
	if player == null or to <= player.realm_idx:
		return
	player.set_realm(to)
	player.melee.hp = player.melee.HP_MAX
	var txt := "修为圆满 · 突破至%s" % Realm.LIST[to]["name"]
	var pw1 := _power_now()
	if pw1 > pw0 + 0.5:
		txt += "\n战力 %s → %s" % [Prog.short_num(pw0), Prog.short_num(pw1)]
	_later(txt, 3.2)


# ---------- 演出 ----------

## 有结婴演出在播：主城的按钮、牌子、提示都让开，也不接操作
func _busy() -> bool:
	return YuanCine.playing != null


## 离线收益结算（Prog.settle_offline：最多 8 小时、按境界的速度；2026-12-04 起打坐删了、离线收益留着），有收益就飘一行；
## 2026-12-10 起够了照常跨境界（_sync_realm）
func _settle_offline(since: float) -> void:
	# PF-36i2：联机时离线收益由服务端在登录时按服务端时钟结算，本机切后台的时长不发奖，只读服务端结果提示。
	if Profile.is_remote():
		_remote_offline()
		return
	var pw0 := _power_now()
	var res: Dictionary = Prog.settle_offline(since)
	if bool(res["realm_up"]):
		_sync_realm(pw0)
	_offline_tip(float(res["secs"]), float(res["gain"]), bool(res["realm_up"]))


## 进程内已提示过的服务端离线结算 id（offline:<下线毫秒>）：重连、换图会重发完整视图，同一段只提示一次
static var _offline_shown := ""


## PF-36i2：读本人视图里服务端给的 offline 结果 {id, secs, gain, realmUp}；视图后到时挂在 refreshed 上再看一次
func _remote_offline() -> void:
	var actions := Profile.remote_actions()
	if actions == null:
		return
	if not actions.refreshed.is_connected(_remote_offline):
		actions.refreshed.connect(_remote_offline)
	if not active or not actions.is_ready():
		return
	var res: Variant = actions.field("offline", {})
	if not res is Dictionary or not res.has("id"):
		return
	var id := str(res["id"])
	if id == _offline_shown:
		return
	_offline_shown = id
	# 修为已在服务端入账、视图里的境界已更新，这里只让主角跟上境界（无法再取入账前战力，不比战力）
	if bool(res["realmUp"]):
		_sync_realm(_power_now())
	_offline_tip(float(res["secs"]), float(res["gain"]), bool(res["realmUp"]))


## 离线闭关提示（单机与联机共用原样式）：不到 0.5 修为不飘
func _offline_tip(secs: float, got: float, realm_up: bool) -> void:
	if secs <= 0.0 or got < 0.5:
		return
	var h := floori(secs / 3600.0)
	var mi := floori(fmod(secs, 3600.0) / 60.0)
	var t := ("离线闭关 %d 小时 %d 分" % [h, mi]) if h > 0 else ("离线闭关 %d 分" % mi)
	t += " · 修为 +" + Prog.short_num(got)
	if realm_up:
		t += " · 突破至" + str(Realm.LIST[Profile.realm()]["name"])
	_later(t, 3.2)


# ---------- 场景范围（back_blur.gd 每帧问） ----------

## 灵田农场那座岛（Farm.ORIGIN，离主城 760 米；12-04 用户：「农场进去后，场景全是模糊的」）。主城这边由 ac_hall 重写
func scene_bounds() -> Array:
	return [Farm.ORIGIN, float(Farm.HN) * Farm.CELL + 30.0, 320.0]


## 头顶的星球（飞过去的地方，不算场景外，不虚化）
func scene_keep() -> Array:
	var out: Array = []
	for pd: Dictionary in Planets.PLANETS:
		var c: Vector3 = pd["pos"]
		out.append(Vector4(c.x, c.y, c.z, float(pd["r"])))
	return out


# ---------- 灵田农场（2026-11-21 场景美术专项；农场和两道透视门由 ac_hall._build_farm 建） ----------

## 按 area 开关两边看得见的东西和两道门
func _apply_area() -> void:
	if farm == null:
		return
	var in_farm := active and area == "farm"
	if farm.plots != null and farm.plots.on != in_farm:
		farm.plots.set_on(in_farm)
	_root.visible = active and not in_farm
	farm.root.visible = in_farm
	_portal_town.on = active and not in_farm
	_portal_farm.on = in_farm
	if active and not _primed:
		# 第一次开主城：两道门都先用固定机位画几帧（载入幕布后面把门里那套不带影子的光照、农场和主城副本的着色器编掉）
		_primed = true
		_portal_town.prime(4)
		_portal_farm.prime(4)


## 主角穿过农场传送门时成对转换位置和朝向，保留主城与农场的来回路线。
func _check_portals() -> void:
	if farm == null or not active:
		return
	var pp := player.global_position
	var moved := pp.distance_to(_prev_p)
	if moved < 12.0 and not meditating and not _busy() and not _abode_open() and not player.dead:
		if area == "town" and _portal_town.crossed(_prev_p, pp):
			_through(_portal_town, "farm")
		elif area == "farm" and _portal_farm.crossed(_prev_p, pp):
			_through(_portal_farm, "town")
	_prev_p = player.global_position


## 穿门：主角（位置、速度、朝向）和镜头（朝向）整体按门对门的变换搬过去 —— 门里画的就是搬过去以后看到的，所以接得上
func _through(p: Portal, to: String) -> void:
	var t := p.xfer()
	var dy := p.xfer_yaw()
	player.global_position = t * player.global_position
	player.velocity = t.basis * player.velocity
	player.face_now(float(player.get("_facing")) + dy)
	if cam != null:
		cam.snap(cam.yaw + dy, cam.pitch, cam.zoom)
	var q := player.global_position
	_last_xz = Vector2(q.x, q.z)
	_prev_p = q
	if main != null:
		var sw: Variant = main.get("swords")
		if is_instance_valid(sw):
			sw.call("dismiss_all")
	area = to
	_apply_area()
	_floor.global_position = Vector3(q.x, ground(q.x, q.z) - 1.0, q.z)
	_veil.color.a = 0.42
	var tw := _veil.create_tween()
	tw.tween_property(_veil, "color:a", 0.0, 0.55).set_ease(Tween.EASE_OUT)
	Sfx.play("hub_warp_out", -9.0, 1.15)
	if to == "farm":
		var rc := farm.plots.ripe_count() if farm.plots != null else 0
		say("灵田农场 · 左边灵宠区（预留），右边种植区" + ("　灵田里有 %d 株可以收了" % rc if rc > 0 else ""), 2.4)
	else:
		say("回到主城", 1.4)


# ---------- 自检 ----------

## 公共的几个自检分支（ac_hall.selftest 见到这些参数就转过来；学院自己的定妆 / 功能自检在 scripts/academy/ac_selftest.gd）
func selftest() -> void:
	if OS.get_cmdline_user_args().has("--cel-hub"):
		# 2026-12-08 三渲二渲染测试：主城四档对照（scripts/cel/cel_shot.gd；用 load：写坏了不连累主城）
		await (load("res://scripts/cel/cel_shot.gd") as GDScript).call("run_hub", self)
		return
	if OS.get_cmdline_user_args().has("--farm-shot"):
		await farm_selftest()
		return
	if OS.get_cmdline_user_args().has("--farm-plant"):
		await farm_plant_selftest()
		return
	for la: String in OS.get_cmdline_user_args():
		if la.begins_with("--lan-test="):
			# 局域网在场的双开自检（lan_selftest.gd）
			await (load("res://scripts/lan_selftest.gd") as GDScript).call("run", self, la.get_slice("=", 1))
			return
	if OS.get_cmdline_user_args().has("--planet-test"):
		# 2026-11-26 星球飞行的自检（planet_selftest.gd；用 load：写坏了不连累主城）
		await (load("res://scripts/planet_selftest.gd") as GDScript).call("run", self)
		return
	if OS.get_cmdline_user_args().has("--arena-duel"):
		# 擂台对决的自检（arena_selftest.gd；用 load：写坏了不连累主城）
		await (load("res://scripts/arena_selftest.gd") as GDScript).call("run", self)
		return


## `-- --hub-shot --farm-shot [--touch]`（2026-11-21 场景美术专项）：农场门和门里的画面（和真走过去拍的对比）、
## 穿门进出、农场里各处定妆和碰撞通行（石阶、殿、篱笆、木桥、草坪、莲池、掉出岛）、帧耗时。截图存 _shots/farm_*.png（手机档加 m_ 前缀）
## 2026-12-12 老主城删了：门的机位改成按学院这道门（_portal_town.frame）的本地坐标摆（门洞底边中点为原点，+Z 是站着看门的那一面），
## 原来那组全景天空盒的截图跟着删了
func farm_selftest() -> void:
	var tree := get_tree()
	var tag := "m_" if mobile else ""
	var shot := func(nm: String) -> Image:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://_shots/farm_%s%s.png" % [tag, nm]))
		return img
	var wait := func(sec: float) -> void:
		await tree.create_timer(sec).timeout
	var view := func(eye: Vector3, at: Vector3, fov: float) -> void:
		cam.cine_xf = Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
		cam.cine_fov = fov
		cam.cine_k = 1.0
	var go := func(pos: Vector3, yaw: float) -> void:
		player.force_ground()
		player.global_position = pos
		player.velocity = Vector3.ZERO
		player.face_now(yaw)
		cam.cine_k = 0.0
		cam.snap(yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
		_last_xz = Vector2(pos.x, pos.z)
		_prev_p = pos
	var walk := func(sec: float, until: Callable) -> float:
		Input.action_press("move_forward")
		var t := 0.0
		while t < sec:
			await tree.process_frame
			t += get_process_delta_time()
			if until.is_valid() and bool(until.call()):
				break
		Input.action_release("move_forward")
		return t
	var O := Farm.ORIGIN
	var gf: Transform3D = _portal_town.frame       # 主城这道门
	var gy := gf.basis.get_euler().y                # 朝着门里走的朝向
	await wait.call(1.5)
	print("[farm] 农场：地面 / 建筑 / 水面网格已建；门里副本 主城门 %d 个节点、农场南门 %d 个节点；灵宠区草坪上立着的杂物顶点 %d（应为 0）、岛沿花树伸到草坪上空的树冠顶点 %d" % [
			_portal_town.copies(), _portal_farm.copies(), int(farm.pet_clutter()[0]), int(farm.pet_clutter()[1])])
	# ---- 1 主城全景、农场门（远 / 近 / 斜）----
	view.call(Vector3(0.0, 88.0, 132.0), Vector3(0.0, 0.0, -6.0), 52.0)
	await wait.call(0.5)
	await shot.call("hub_overview")
	var gate_views := [["gate_far", gf * Vector3(18.0, 11.0, 52.0), gf * Vector3(0.0, 4.0, 0.0), 62.0],
			["gate_near", gf * Vector3(0.5, 5.5, 22.0), gf * Vector3(0.0, 3.6, 0.0), 62.0],
			["gate_oblique", gf * Vector3(-13.0, 4.0, 14.0), gf * Vector3(0.0, 3.6, 0.0), 62.0]]
	var diffs: Array = []
	for g: Array in gate_views:
		view.call(g[1], g[2], float(g[3]))
		await wait.call(0.6)
		# 量门里的画面：先拍一张不带门外特效的（溢光不算）、再拍一张连门面片也藏起来的 —— 两张不一样的地方就是门洞
		await shot.call(str(g[0]))
		_portal_town.set_fx_visible(false)
		await wait.call(0.15)
		var img_p: Image = await shot.call(str(g[0]) + "_nofx")
		_portal_town.set_view_visible(false)
		await wait.call(0.15)
		var img_c: Image = await shot.call(str(g[0]) + "_hole")
		_portal_town.set_view_visible(true)
		_portal_town.set_fx_visible(true)
		# 门里画面对不对：同一个镜头按门对门的变换搬到农场那边（真走过去），拍一张比门洞里那块
		var cxf: Transform3D = cam.cam.global_transform
		var t := _portal_town.xfer()
		player.process_mode = Node.PROCESS_MODE_DISABLED       # 主角还站在主城：先定住，别按农场的地面往下掉
		area = "farm"
		_apply_area()
		cam.cine_xf = t * cam.cine_xf
		await wait.call(0.5)
		var img_b: Image = await shot.call(str(g[0]) + "_truth")
		area = "town"
		_apply_area()
		player.process_mode = Node.PROCESS_MODE_INHERIT
		cam.cine_xf = Transform3D(Basis.looking_at((g[2] as Vector3) - (g[1] as Vector3), Vector3.UP), g[1])
		await wait.call(0.3)
		var md: Array = _masked_diff(img_p, img_c, img_b)
		diffs.append("%s 门洞 %d 个采样点、平均色差 %.1f / 255（门洞里画的 vs 主城原本门后那块：%.1f）" % [g[0], int(md[0]), float(md[1]), float(md[2])])
		if cxf.origin.distance_to(cam.cam.global_transform.origin) > 0.5:
			diffs.append("（镜头没回原位）")
	print("[farm] 门里的画面 vs 真走过去拍的：" + "；".join(diffs))
	# ---- 2 穿门：从门前往门里走 ----
	go.call(_portal_town.front(7.0), gy)
	await wait.call(0.8)
	await shot.call("walk_0_before")
	var draws0 := int(_portal_town.drawn())
	var tw: float = await walk.call(4.0, func() -> bool: return area == "farm")
	var arrived := area == "farm"
	await wait.call(0.15)
	await shot.call("walk_1_just_in")
	await wait.call(0.9)
	await shot.call("walk_2_arrived")
	var lp := Farm.gate_in().affine_inverse() * player.global_position
	print("[farm] 穿门进农场：用时 %.1fs 进了=%s 落点在南门里 %.1f 米（横偏 %.1f）脚下高 %.2f 镜头朝向 %.2f（应约 0 = 朝北）门里画面画过 %d 帧" % [
			tw, arrived, -lp.z, lp.x, player.global_position.y - O.y, wrapf(cam.yaw, -PI, PI), int(_portal_town.drawn()) - draws0])
	# ---- 3 农场定妆 ----
	var farm_views := [["overview", Vector3(0.0, 70.0, 94.0), Vector3(0.0, -2.0, -6.0), 50.0], ["overview2", Vector3(0.0, 46.0, 84.0), Vector3(0.0, 0.0, -14.0), 62.0],
			["pet_lawn", Vector3(-30.0, 18.0, 52.0), Vector3(-33.0, 0.0, 6.0), 62.0], ["fields", Vector3(10.0, 13.0, 44.0), Vector3(36.0, 0.0, 2.0), 62.0],
			["hall", Vector3(0.0, 9.0, 2.0), Vector3(0.0, 6.0, -44.0), 60.0], ["wheel", Vector3(34.0, 6.0, -8.0), Vector3(47.0, 2.0, -22.0), 58.0],
			["back_gate", Vector3(0.0, 5.0, 22.0), Vector3(0.0, 4.0, 40.0), 62.0], ["plaza", Vector3(12.0, 7.0, 6.0), Vector3(0.0, 0.0, -12.0), 62.0]]
	for v: Array in farm_views:
		view.call(O + (v[1] as Vector3), O + (v[2] as Vector3), float(v[3]))
		await wait.call(0.55)
		await shot.call("f_" + str(v[0]))
	cam.cine_k = 0.0
	# ---- 4 农场里走一走：石阶、殿、篱笆、木桥、草坪、莲池、掉出岛 ----
	var res: Array = []
	go.call(O + Vector3(0.0, 0.1, -14.0), 0.0)
	await wait.call(0.3)
	await walk.call(3.2, Callable())
	var on_top := player.global_position.y - O.y
	res.append("走上石阶：高 %.2f（石台 %.1f）z=%.1f" % [on_top, Farm.TERRACE_H, player.global_position.z - O.z])
	await walk.call(3.0, Callable())
	res.append("接着往殿里走：停在 z=%.1f（殿前沿约 -40，应进不去）" % (player.global_position.z - O.z))
	go.call(O + Vector3(6.6, 0.1, 20.0), -PI * 0.5)
	await wait.call(0.3)
	await walk.call(2.0, Callable())
	res.append("朝篱笆走：停在 x=%.1f（篱笆在 9，应过不去）" % (player.global_position.x - O.x))
	go.call(O + Vector3(6.6, 0.1, 1.0), -PI * 0.5)
	await wait.call(0.3)
	await walk.call(2.4, Callable())
	res.append("从篱笆口过木桥进菜地：到 x=%.1f 高 %.2f（应 > 13、站在桥 / 地上）" % [player.global_position.x - O.x, player.global_position.y - O.y])
	go.call(O + Vector3(-10.0, 0.1, 10.0), PI * 0.5)
	await wait.call(0.3)
	var x0 := player.global_position.x
	await walk.call(3.5, Callable())
	res.append("草坪上往西走 3.5 秒：走了 %.1f 米、所在分区 %s（一路没被挡）" % [x0 - player.global_position.x, farm.zone_of(player.global_position)])
	go.call(O + Vector3(-12.0, 0.1, -18.0), 0.0)
	await wait.call(0.3)
	await walk.call(1.6, Callable())
	res.append("走进莲池：脚下高 %.2f（水里应约 -1.1）" % (player.global_position.y - O.y))
	go.call(O + Vector3(-90.0, 5.0, 0.0), 0.0)
	await wait.call(4.0)
	res.append("走出岛外 4 秒后：离农场出生点 %.1f 米（应送回）" % player.global_position.distance_to(farm.spawn_point()))
	print("[farm] " + "；".join(res))
	# ---- 5 帧耗时：主城看着门 / 背对门、农场里 ----
	var perf := []
	go.call(_portal_town.front(14.0), gy)
	area = "town"
	_apply_area()
	go.call(_portal_town.front(14.0), gy)
	await wait.call(1.0)
	perf.append("主城看着门 " + await _perf_probe(2.0))
	await shot.call("perf_town_gate")
	# 同一个机位、同一个进程里交替开 / 关门里的画面，量它自己的开销（这台机器的显卡常被别的窗口占着，跨进程比不准）
	var ab: Array = []
	for k in 4:
		_portal_town.on = k % 2 == 1
		await wait.call(0.4)
		ab.append(("开" if k % 2 == 1 else "关") + " " + await _perf_probe(1.5))
	_portal_town.on = true
	perf.append("同机位门里画面 关 / 开 交替：" + " | ".join(ab))
	go.call(_portal_town.front(14.0), gy + PI)
	await wait.call(1.0)
	perf.append("主城背对门 " + await _perf_probe(2.0))
	go.call(O + Vector3(0.0, 0.1, 30.0), 0.0)
	area = "farm"
	_apply_area()
	go.call(O + Vector3(0.0, 0.1, 30.0), 0.0)
	await wait.call(1.0)
	perf.append("农场里朝北 " + await _perf_probe(2.0))
	go.call(O + Vector3(0.0, 0.1, 22.0), PI)
	await wait.call(1.0)
	perf.append("农场里看着南门（门里画主城）" + await _perf_probe(2.0))
	await shot.call("perf_farm_gate")
	print("[farm] 帧耗时：" + "；".join(perf))
	# ---- 6 从南门走回主城 ----
	go.call(O + Vector3(0.0, 0.1, 33.0), PI)
	await wait.call(0.5)
	var tb: float = await walk.call(4.0, func() -> bool: return area == "town")
	await wait.call(0.8)
	await shot.call("back_in_town")
	var lb := gf.affine_inverse() * player.global_position
	print("[farm] 从南门走回主城：用时 %.1fs 回到主城=%s 离主城农场门 %.1f 米、在门前=%s 镜头朝向 %.2f（应约 %.2f = 背对门）" % [tb, area == "town",
			Vector2(lb.x, lb.z).length(), lb.z > 0.0, wrapf(cam.yaw, -PI, PI), wrapf(gy + PI, -PI, PI)])


## 门里画面对不对：mask = 门面片藏起来前后不一样的像素（就是门洞），往里收几个像素（避开四周的流光）；
## 返回 [采样点数, 门洞里 a 和 truth 的平均色差, 门洞里 a 和 hole（门后原本的主城）的平均色差 —— 对照：不对的话大概这么大]
static func _masked_diff(a: Image, hole: Image, truth: Image) -> Array:
	var w := a.get_width()
	var h := a.get_height()
	var m := 12
	var n := 0
	var s_t := 0.0
	var s_h := 0.0
	for y in range(m, h - m, 3):
		for x in range(m, w - m, 3):
			var ok := true
			for o: Vector2i in [Vector2i(0, 0), Vector2i(m, 0), Vector2i(-m, 0), Vector2i(0, m), Vector2i(0, -m)]:
				var c1 := a.get_pixel(x + o.x, y + o.y)
				var c2 := hole.get_pixel(x + o.x, y + o.y)
				if absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b) < 0.08:
					ok = false
					break
			if not ok:
				continue
			var ca := a.get_pixel(x, y)
			var cb := truth.get_pixel(x, y)
			var ch := hole.get_pixel(x, y)
			s_t += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			s_h += (absf(ca.r - ch.r) + absf(ca.g - ch.g) + absf(ca.b - ch.b)) / 3.0
			n += 1
	return [n, s_t / maxf(float(n), 1.0) * 255.0, s_h / maxf(float(n), 1.0) * 255.0]


## 量 sec 秒的帧耗时：中位 / 最长（毫秒）、绘制调用、图元
func _perf_probe(sec: float) -> String:
	var tree := get_tree()
	var ts: Array[float] = []
	var t0 := Time.get_ticks_usec()
	var acc := 0.0
	while acc < sec:
		await tree.process_frame
		var t1 := Time.get_ticks_usec()
		var d := float(t1 - t0) / 1000.0
		t0 = t1
		ts.append(d)
		acc += d / 1000.0
	ts.sort()
	return "中位 %.1f ms 最长 %.1f ms 绘制调用 %d 图元 %dk" % [ts[ts.size() / 2], ts[ts.size() - 1], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)]


## `-- --hub-shot --farm-plant [--touch]`（2026-11-23 灵田种植）：自检在 farm_selftest.gd（同日下午灵田改成 4×4 格、按钮改成 整备 / 播种 / 收获 时挪过去的）
func farm_plant_selftest() -> void:
	await load("res://scripts/farm_selftest.gd").call("run", self)
