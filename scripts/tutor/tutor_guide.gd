extends Node3D
## 基础教学学完后第一次在主城：引着去第一颗星球（木兰草原）开打（2026-12-08，用户原话：
## 「所有教学做完后，玩家第一次进入大厅，要有个视觉引导，告诉玩家要去前面第一个星球战斗」）。
## 三样：
##   ① 3D：从主角起飞的地方一路排到木兰跃迁圈里的一串金色光环（和教学场「御剑飞行」那一步同一种环），
##      穿过去一个收一个，下一个在闪 —— 照着教学里练过的穿环飞过去，最后一个环已经在跃迁距离里，穿过去就开黑洞进图；
##   ② 屏幕：圈住木兰 + 白气泡「木兰草原 / 第一站：飞过去战斗」（tutor_ui.set_sky 那套）；星球不在画面里时，屏幕边上一只粉色箭头指过去；
##   ③ 顶部一条说明（怎么起飞）。
## 存档 tutor.guide：1 该引（基础章学完 / 跳过时记，tutor_level._mark_done）→ 2 引完（真的进了木兰）。老存档没有这一项，不引。
## tutor_hub.gd 建，挂在主城的星球组（hub_planets）下：主城关掉 / 进农场时跟着藏。界面开着（背包、商店…）时 2D 标注先收起来。
## 故意不写 class_name。

const Store := preload("res://scripts/tutor/tutor_store.gd")
const TutorUI := preload("res://scripts/tutor/tutor_ui.gd")
const Planets := preload("res://scripts/hub_planets.gd")
const Sfx := preload("res://scripts/sfx.gd")

const N := 8                     # 光环个数
const TARGET := 0                # 木兰草原（hub_planets.PLANETS 的下标）
const GOLD := Color(1.0, 0.76, 0.16)

var main: Node
var tutor_hub: Node              # tutor_hub.gd（问它主城这会儿清不清闲）
var player: Player
var ui: CanvasLayer
var pts: Array[Vector3] = []     # 光环中心（自检读）
var radii: Array[float] = []
var ring_i := 0                  # 下一个要穿的环
var _rings: Array[MeshInstance3D] = []
var _last := Vector3.INF
var _t := 0.0
var _built := false


func _ready() -> void:
	process_priority = 1100          # 镜头（camera_rig，1000）这一帧摆好之后再投影，标注才不会拖在星球后面
	ui = TutorUI.new()
	ui.name = "TutorGuideUI"
	ui.set("player", player)
	ui.set("touch", main.get("touch") != null)
	ui.set("touch_ctl", main.get("touch"))
	ui.set("sky_badge", "战")
	add_child(ui)
	print("[tutor] 主城引导：去第一颗星球 %s" % str(Planets.PLANETS[TARGET]["name"]))


func _planet() -> Vector3:
	var pl := get_parent() as Node3D
	var p: Vector3 = Planets.PLANETS[TARGET]["pos"]
	return pl.to_global(p) if pl != null else p


## 一串光环：从主角头顶前方起，先往上拱、再朝星球拉过去，最后一个落在跃迁距离里（hub_planets.JUMP_D）
func _build() -> void:
	_built = true
	var c := _planet()
	var r: float = Planets.PLANETS[TARGET]["r"]
	var p0 := player.global_position
	var flat := Vector3(c.x - p0.x, 0.0, c.z - p0.z).normalized()
	# 先陡着往上拔（主城的楼顶、石墙都在二三十米以内，别让人贴着屋顶穿），再平着朝星球拉过去
	var s := p0 + flat * 12.0 + Vector3.UP * 9.0
	var e := c - (c - s).normalized() * (r + Planets.JUMP_D - 30.0)
	var q := s + flat * 30.0 + Vector3.UP * 70.0
	for i in N:
		var t := float(i) / float(N - 1)
		var u := 1.0 - t
		var p := u * u * s + 2.0 * u * t * q + t * t * e
		var tan := (2.0 * u * (q - s) + 2.0 * t * (e - q)).normalized()
		var rad := lerpf(3.6, 10.0, t)
		pts.append(p)
		radii.append(rad)
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = rad * 0.86
		tm.outer_radius = rad
		tm.rings = 64
		mi.mesh = tm
		mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, tan)), p)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, tan)), p)
		_rings.append(mi)
	_tint()


func _mat(a: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(GOLD.r, GOLD.g, GOLD.b, a)
	if a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _tint() -> void:
	for i in _rings.size():
		_rings[i].visible = i >= ring_i
		_rings[i].material_override = _mat(1.0 if i == ring_i else 0.45)


func _hub_ok() -> bool:
	var hub: Variant = main.get("hub")
	return main.get("level") == null and not bool(main.get("_switching")) and hub != null and is_instance_valid(hub) \
			and bool(hub.get("active")) and String(hub.get("area")) == "town"


func _process(dt: float) -> void:
	_t += dt
	# 进了木兰 = 引完
	if main.get("level") != null and String(main.get("_level_id")) == "mulan":
		Store.set_state("guide", 2)
		print("[tutor] 主城引导完成：进了 %s" % str(Planets.PLANETS[TARGET]["name"]))
		queue_free()
		return
	if not _hub_ok():
		ui.call("clear_sky")
		return
	if not _built:
		_build()
	_pass_tick()
	if ring_i < _rings.size():
		var k := 1.0 + 0.08 * sin(_t * 6.0)
		var mi := _rings[ring_i]
		mi.global_transform.basis = mi.global_transform.basis.orthonormalized().scaled(Vector3(k, k, k))
	var idle: bool = tutor_hub == null or bool(tutor_hub.call("_hub_idle"))
	if not idle:
		ui.call("clear_sky")
		return
	_overlay()


## 穿环：这一帧走过的线段离环心够近；跳着穿了后面的也算
func _pass_tick() -> void:
	var c := player.center()
	if _last == Vector3.INF:
		_last = c
	for j in range(ring_i, pts.size()):
		var ab := c - _last
		var t := clampf((pts[j] - _last).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if (_last + ab * t).distance_to(pts[j]) < radii[j] + 1.0:
			ring_i = j + 1
			Sfx.play("pickup", -4.0, 1.0 + 0.05 * float(j))
			Vfx.space_ring(pts[j], radii[j] * 1.4, GOLD, 0.45, 0.05)
			_tint()
			break
	_last = c


func _overlay() -> void:
	var cam: CameraRig = main.get("cam")
	if cam == null:
		return
	var c3 := cam.cam
	var vs := get_viewport().get_visible_rect().size
	var p3 := _planet()
	var nm := str(Planets.PLANETS[TARGET]["name"])
	var marks: Array = []
	var behind := c3.is_position_behind(p3)
	var p := c3.unproject_position(p3)
	var inset := 90.0
	if not behind and p.x > inset and p.y > inset and p.x < vs.x - inset and p.y < vs.y - inset:
		var e := c3.unproject_position(p3 + c3.global_transform.basis.x * float(Planets.PLANETS[TARGET]["r"]))
		marks.append({"p": p, "r": p.distance_to(e), "t": nm, "s": "第一站：飞过去战斗", "hot": true})
	else:
		# 不在画面里：屏幕边上一只箭头指过去。按镜头自己的坐标算方向（在身后时也分得清该往左还是往右转）；
		# 在身后就只指左 / 右（指上会钻到顶部说明条底下）
		var v := c3.global_transform.basis.inverse() * (p3 - c3.global_position)
		var d := Vector2(v.x, -v.y)
		if v.z > 0.0:
			d = Vector2(1.0 if v.x >= 0.0 else -1.0, -0.2)
		if d.length_squared() < 1e-4:
			d = Vector2.RIGHT
		var mid := vs * 0.5
		var hw := mid - Vector2(inset, inset)
		var k := minf(hw.x / maxf(absf(d.x), 1e-3), hw.y / maxf(absf(d.y), 1e-3))
		var ep := mid + d * k
		ep.y = clampf(ep.y, 190.0, vs.y - 120.0)      # 顶上是说明条（到 124 像素），底下是摇杆 / 按钮
		marks.append({"p": ep, "off": true, "ang": d.angle(), "t": nm})
	var touch := bool(ui.get("touch"))
	var key := "飞" if player.is_light_mode() else "跳"
	var sub := ("按住右上角「%s」起飞，抬头往前推，穿过金色光环一直飞进星球" % key) if touch else "按 F 起飞，鼠标往上抬、按住 W，穿过金色光环一直飞进星球"
	ui.call("set_sky", marks, "去第一颗星球战斗：%s" % nm, sub)
