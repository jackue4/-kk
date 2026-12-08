extends Node3D
## 万仙斗法场的入口（2026-12-03 第三轮，替掉青龙擂外那个黑洞 brawl_gate.gd 的入口用法）。
## 用户：「进入斗法场的时候好卡，避免卡顿，可以不要用传送加载那套机制，然后我希望入口放在大厅的正前面，黑洞的效果复用训练场的黑洞」
##   · 「训练场的黑洞」= 试剑台（老大厅）里那扇悬空的宇宙之门（level_portal.gd：星空门心、紫白门沿、绕门的碎石、阵台和光柱）——原样摆一扇。
##     用户又说「这个黑洞放在原来大厅的位置，把之前大厅四个没用的门删掉，位置留给这个黑洞」：摆在北墙前的石台正中（原来四道拱门那一带，
##     门删了，hub_hall.DOORS = false），从南口顺着中轴线一路看过去，广场紫晶后面就是它；门心悬在半空、门下是阵台。
##   · 进门：在门下的阵台上站定一会儿 → 光柱把人接上去、飞进门心（路过不会被吸进去）；或者直接飞进门里。
##   · 不再走「空间跳跃 + 黑场载入」：斗法场在主角逛主城的时候就由 main.brawl_prebuild 后台一帧一点地建好了，
##     飞进门心那一下只盖一层很短的光幕（0.15 秒亮起 → 一帧换场 → 0.5 秒褪去），换场本身就是把那边亮出来、这边藏起来。
##   · 12-04 用户：「换一下黑洞的入口，放在大厅中间的位置，中间喷泉保留，上面旋转的装饰去掉，换成黑洞入口」——
##     挪到广场正中的灵泉台上空（紫晶不建了，hub_hall.LANDMARK = false），整扇门缩到 0.85、门的下沿离泉顶一米多；
##     门脚那圈阵台 / 地光藏起来（埋在灵泉台里会从台阶缝里露出来），光柱留着——像是从泉心升起来接到门上。
##     进门：跳上灵泉台、在台上站定 → 光柱接引；或者直接飞进门心。
## 故意不写 class_name：用 preload 引用。

const LevelPortal := preload("res://scripts/level_portal.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Sfx := preload("res://scripts/sfx.gd")

const AT_Z := 0.0                # 门在主城中轴线上的位置：广场正中的灵泉台（12-03 第一版在北墙前石台 z -47）
const SCALE := 0.85              # 门整体缩放（level_portal 原大：门洞半径 12 米、门心离地 17.5 米）
const LIFT_Y := 0.95             # 门的原点再往上抬：门的下沿离地约 5.6 米，灵泉台顶约 4.5 米
const STAND_R := 8.8             # 站在灵泉台上（台的实心格 ±9.4 米、高 1 米）才算
const STAND_UP := 0.55           # 脚比广场地面高这么多 = 站在台上
const STAND_T := 0.55            # 站定多久
const LIFT_T := 1.0              # 接上去要多久
const PREBUILD_IDLE := 3.0       # 进了主城、闲着这么久才开始后台建斗法场

var hub: Node
var main: Node
var player: Player
var portal: Node3D               # level_portal.gd 的那扇宇宙之门
var _still := 0.0
var _busy := false
var _cool := 0.0
var _need_leave := false
var _idle := 0.0
var _hinted := false
var _veil: CanvasLayer
var _veil_rect: ColorRect
var _veil_text: Label


## 主城 _ready 里调：门摆在南口石道正前方
static func hub_entry(h: Node) -> Node3D:
	var e: Node3D = (load("res://scripts/brawl/brawl_entry.gd") as GDScript).new()
	e.name = "BrawlEntry"
	e.set("hub", h)
	e.set("main", h.get("main"))
	e.set("player", h.get("player"))
	(h.get("_root") as Node3D).add_child(e)
	var gy := float(h.call("ground", 0.0, AT_Z))
	e.global_position = Vector3(0.0, gy, AT_Z)
	return e


## 回到主城的落点（main._return_to_hall 走老路时用：hub.return_point(-2)）：灵泉台南边的广场上，面朝北
static func hub_return(h: Node) -> Vector3:
	var p := Vector3(0.0, 0.0, AT_Z + 14.0)
	p.y = float(h.call("ground", p.x, p.z)) + 0.1
	return p


func _ready() -> void:
	portal = LevelPortal.new()
	portal.name = "BrawlPortal"
	portal.set("title", "万仙斗法场")
	portal.set("subtitle", "登上灵泉 · 站定接引")
	portal.set("font", hub.get("font") if hub != null else null)
	portal.set("stone", Color(0.62, 0.6, 0.66))
	add_child(portal)
	# 悬在灵泉台上空：缩一点、抬一点；门脚的阵台 / 阵纹 / 地光埋在泉台里会从层与层之间露出来，藏掉（光柱留着）
	portal.rotation.y = 0.0
	portal.scale = Vector3.ONE * SCALE
	portal.position.y = LIFT_Y
	var keep: Array = [portal.get("_disc"), portal.get("_shards")]
	for c: Node in portal.get_children():
		if c is MeshInstance3D and not (c in keep):
			var mesh: Mesh = (c as MeshInstance3D).mesh
			var beam := mesh is CylinderMesh and not (mesh as CylinderMesh).cap_top
			(c as MeshInstance3D).visible = beam
	# 进门由这里管（站定接引 / 飞进门心）：level_portal 自己那个「走到正下方就进」的触发区关掉
	var area: Area3D = portal.get("_area")
	if area != null:
		area.monitoring = false


func _process(dt: float) -> void:
	_cool -= dt
	_tick_prebuild(dt)
	if _busy or player == null or not is_instance_valid(player) or hub == null or not bool(hub.get("active")):
		_still = 0.0
		return
	if str(hub.get("area")) != "town" or player.dead or player.process_mode == Node.PROCESS_MODE_DISABLED:
		_still = 0.0
		return
	var pp := player.global_position
	var flat := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
	if _need_leave:
		if flat > 10.0:
			_need_leave = false
		return
	if _cool > 0.0:
		return
	# 飞进门心：直接进
	var c: Vector3 = portal.call("center")
	if not player.is_on_floor() and (pp + Vector3(0.0, 0.9, 0.0)).distance_to(c) < LevelPortal.RADIUS * SCALE * 0.62:
		_go(false)
		return
	# 灵泉台上站定 → 接引
	var hv := Vector2(player.velocity.x, player.velocity.z).length()
	if flat < STAND_R and player.is_on_floor() and pp.y > global_position.y + STAND_UP and hv < 1.2:
		_still += dt
		if not _hinted and _still > 0.15:
			_hinted = true
			hub.call("say", "灵泉台上站定 · 光柱接引入万仙斗法场", 1.2)
		if _still >= STAND_T:
			_go(true)
	else:
		_still = 0.0
		if flat > STAND_R + 3.0:
			_hinted = false


## 主角在主城里闲着够久了：让 main 在后台开始建斗法场（建的过程中主角离开主城就停一停）
func _tick_prebuild(dt: float) -> void:
	if main == null or not main.has_method("brawl_prebuild"):
		return
	var cache: Node = main.get("brawl_cache")
	var in_hub := bool(hub.get("active")) and main.get("level") == null
	if cache != null and is_instance_valid(cache):
		if not bool(cache.get("built")):
			cache.set("hold", not in_hub and not bool(cache.get("rush")))
		return
	if not in_hub or bool(main.get("_switching")) or not bool(main.call("brawl_prebuild_ok")):
		_idle = 0.0
		return
	_idle += dt
	if _idle >= PREBUILD_IDLE:
		main.call("brawl_prebuild")


func _can_go() -> bool:
	if main == null or bool(main.get("_switching")) or main.get("level") != null:
		return false
	if bool(hub.call("_busy")) or bool(hub.get("meditating")) or bool(hub.call("duel_busy")) or bool(hub.call("_abode_open")):
		return false
	var lu: Node = main.get("level_ui")
	if lu != null and bool(lu.call("is_open")):
		return false
	if Profile.in_raid():
		hub.call("say", Profile.RAID_LOCK, 2.4)
		_cool = 3.0
		return false
	return true


## 进门：（站定的）光柱把人接上去 → 飞进门心 → 光幕一亮 → main 一帧换场 → 光幕褪去、空间波动
func _go(lift: bool) -> void:
	if _busy or not _can_go():
		return
	_busy = true
	_still = 0.0
	main.call("brawl_rush")         # 还没在后台建完：从现在起放开预算赶工（下面接引 + 光幕的这一秒多也在建）
	var c: Vector3 = portal.call("center")
	if lift:
		Sfx.play("ascend", -12.0, 0.9)
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.velocity = Vector3.ZERO
		var p0 := player.global_position
		var target := c - Vector3(0.0, 0.9, 0.0)
		var t := 0.0
		while t < LIFT_T:
			await get_tree().process_frame
			t += get_process_delta_time()
			var k := clampf(t / LIFT_T, 0.0, 1.0)
			var e := k * k * (1.6 - 0.6 * k)       # 先慢后快：被光柱拽上去
			var side := sin(k * PI) * 0.6
			player.global_position = p0.lerp(target, e) + Vector3(side * 0.3, 0.0, 0.0)
	else:
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.velocity = Vector3.ZERO
	# 光幕：门里星空的紫白色一下亮满屏
	_ensure_veil()
	_veil.visible = true
	_veil_text.text = ""
	var tw := create_tween()
	tw.tween_property(_veil_rect, "color:a", 1.0, 0.15).set_ease(Tween.EASE_IN)
	await tw.finished
	Sfx.play("ascend", -10.0, 1.25)
	var ok := bool(await main.call("brawl_swap_in", _veil_text))
	if not ok:
		player.process_mode = Node.PROCESS_MODE_INHERIT
		_veil_text.text = ""
		var tw0 := create_tween()
		tw0.tween_property(_veil_rect, "color:a", 0.0, 0.4)
		await tw0.finished
		_veil.visible = false
		_busy = false
		_need_leave = true
		return
	_veil_text.text = ""
	var j: Node = main.call("_space_jump") if main.has_method("_space_jump") else null
	if j != null and j.has_method("_ripple"):
		j.call("_ripple", player.global_position + Vector3(0.0, 1.0, 0.0), 3.0, 46.0, 1.2)
	var cam: CameraRig = main.get("cam")
	if cam != null:
		cam.add_trauma(0.3)
	var tw2 := create_tween()
	tw2.tween_property(_veil_rect, "color:a", 0.0, 0.55).set_ease(Tween.EASE_OUT)
	await tw2.finished
	_veil.visible = false
	_busy = false
	_need_leave = true


## 从斗法场回来（main.brawl_swap_out）：先走开再回来才算，免得一落地又被接走
func on_return() -> void:
	_need_leave = true
	_cool = 3.0
	_still = 0.0


func _ensure_veil() -> void:
	if _veil != null:
		return
	_veil = CanvasLayer.new()
	_veil.layer = 90
	_veil.visible = false
	main.add_child(_veil)
	_veil_rect = ColorRect.new()
	_veil_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil_rect.color = Color(0.86, 0.8, 1.0, 0.0)
	_veil_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.add_child(_veil_rect)
	_veil_text = Label.new()
	_veil_text.set_anchors_preset(Control.PRESET_CENTER)
	_veil_text.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_veil_text.grow_vertical = Control.GROW_DIRECTION_BOTH
	_veil_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 2026-12-08 晴空漫画风：换场那一帧的字用得意黑、白字粗墨边
	_veil_text.add_theme_font_size_override("font_size", 32)
	_veil_text.add_theme_color_override("font_color", Color.WHITE)
	_veil_text.add_theme_color_override("font_outline_color", Color("161a26"))
	_veil_text.add_theme_constant_override("outline_size", 10)
	var f: Variant = (load("res://scripts/vivid/vk.gd") as GDScript).call("title")
	if not (f is Font) and hub != null:
		f = hub.get("font")
	if f is Font:
		_veil_text.add_theme_font_override("font", f as Font)
	_veil_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.add_child(_veil_text)


func _exit_tree() -> void:
	if _veil != null and is_instance_valid(_veil):
		_veil.queue_free()
