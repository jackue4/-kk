extends Node3D
## 基础教学学完后第一次在主城：引着去第一张图开打（2026-12-08，用户原话：
## 「所有教学做完后，玩家第一次进入大厅，要有个视觉引导，告诉玩家要去前面第一个星球战斗」）。
## 这里是公共的底子：一串金色光环（和教学场「御剑飞行」那一步同一种环），穿过去一个收一个、下一个在闪；屏幕上的标注（tutor_ui.set_sky 那套）；
## 进了涩谷 = 引完（存档 tutor.guide：1 该引 → 2 引完；老存档没有这一项，不引）。
## 去哪、环怎么排、屏幕上写什么（_planet / _build / _overlay）由学院大厅的子类 scripts/academy/ac_guide.gd 给（引着走到涩谷那座传送门）。
## 2026-12-12 老主城删了：原来引着飞进天上涩谷星球的那套（光环拱上天、圈住星球）跟着删了。
## tutor_hub.gd 建，挂在大厅根节点下：主城关掉 / 进农场时跟着藏。界面开着（背包、商店…）时 2D 标注先收起来。
## 故意不写 class_name。

const Store := preload("res://scripts/tutor/tutor_store.gd")
const TutorUI := preload("res://scripts/tutor/tutor_ui.gd")
const Sfx := preload("res://scripts/sfx.gd")

const TARGET_ID := "city"        # 进了这张图 = 引完（新手关涩谷）
const TARGET_NAME := "涩谷"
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
	print("[tutor] 主城引导：去 %s" % TARGET_NAME)


## 目标在哪（屏幕标注圈住的点）：子类给
func _planet() -> Vector3:
	return Vector3.ZERO


## 排一串光环（填 pts / radii / _rings，最后 _tint()）：子类给
func _build() -> void:
	_built = true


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
	# 进了涩谷 = 引完
	if main.get("level") != null and String(main.get("_level_id")) == TARGET_ID:
		Store.set_state("guide", 2)
		print("[tutor] 主城引导完成：进了 %s" % TARGET_NAME)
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


## 屏幕上的标注（ui.set_sky）：子类给
func _overlay() -> void:
	pass
