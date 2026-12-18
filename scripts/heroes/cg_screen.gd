extends CanvasLayer
## 苍鸿（剑）大招的屏幕层效果（2026-12-14，shaders/cg_screen.gdshader；_tasks/sword_skills/DESIGN.md）。
## 负责人：「黑闪 + 屏幕类似出现幻视的表现，类似那种镜头波动，fov 瞬间放大缩小的那种 2d 屏幕效果，
## 屏幕效果也非常重要，好的屏幕效果可以更好的让技能表现更丰富」。
## 两种用法：
##   kick(host, at, power)          一次性的一下（剑气收势、落剑）：画面一缩一弹 + 折射环 + 红蓝错开，放完自己收
##   new() + tension / impact()     一场戏用（一剑开天门，cg_cine3.gd 建）：蓄的时候每帧写 tension（画面慢慢收紧、压暗、微微起伏），
##                                  劈到底那一下调 impact()：黑闪三连、视野猛地放大再弹回、两圈折射环、幻视重影慢慢合拢、集中线
## 时间全按真实时间走（顿帧的时候画面是停的，这一层照样在动 —— 冲击那一下就是靠它撑住的）。
## 每一个都要把屏幕抄一遍，所以同一时刻只留一个。只有放招的人自己看得到。故意不写 class_name。

const SH := preload("res://shaders/cg_screen.gdshader")

const LIFE := 1.5             # 冲击之后多久算放完

static var _one: CanvasLayer = null
static var kicks := 0         # 自检用

var power := 1.0
var black := false            # 带不带黑闪和集中线
var tint := Color(1.0, 0.22, 0.32)
var world := Vector3.INF      # 冲击点（世界坐标；每帧投到屏幕上）
var tension := 0.0            # 0 ~ 1：外面每帧写
var grade := 0.0              # 0 ~ 1：整屏往赤 / 品红上靠（外面每帧写）
var surge := 0.0              # 0 ~ 1：持续的放射模糊（外面每帧写）
var bars := 0.0               # 上下黑边（屏高的几成）
var keep := false             # true = 外面管什么时候收

var _hit_us := -1
var _rect: ColorRect
var _mat: ShaderMaterial


## 一次性的一下。at = 冲击点（世界坐标），pw = 0 ~ 1 多重
static func kick(host: Node, at: Vector3, pw: float, with_black := false, col := Color(1.0, 0.22, 0.32)) -> void:
	if DisplayServer.get_name() == "headless" or host == null or not host.is_inside_tree():
		return
	if is_instance_valid(_one):
		if bool(_one.get("keep")) or float(_one.get("power")) > pw + 0.01:
			return      # 一场戏正放着 / 上一下比这一下重：不抢
		_one.queue_free()
	var n: CanvasLayer = (load("res://scripts/heroes/cg_screen.gd") as GDScript).new()
	host.get_tree().root.add_child(n)
	n.set("tint", col)
	n.call("impact", at, pw, with_black)


## 载入时预热：这张着色器画在画布上，交一个带着两像素小片的空节点出去，把它编出来（第一次放别卡那一下）
static func warm_node() -> Node3D:
	var holder := Node3D.new()
	var cr := ColorRect.new()
	cr.size = Vector2(2.0, 2.0)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("ghost", 0.01)
	m.set_shader_parameter("blur", 0.05)
	m.set_shader_parameter("flash", 0.5)
	m.set_shader_parameter("lines", 0.5)
	m.set_shader_parameter("mono", 0.5)
	m.set_shader_parameter("grade", 0.5)
	cr.material = m
	holder.add_child(cr)
	return holder


func _ready() -> void:
	layer = 2      # 在伤害数字（3）和界面（10）底下：只动画面，数字和按钮不跟着晃、照样看得清
	process_priority = 30
	if is_instance_valid(_one) and _one != self:
		_one.queue_free()
	_one = self
	_mat = ShaderMaterial.new()
	_mat.shader = SH
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)


func _exit_tree() -> void:
	if _one == self:
		_one = null


func impact(at: Vector3, pw: float, with_black: bool) -> void:
	world = at
	power = clampf(pw, 0.0, 1.5)
	black = with_black
	_hit_us = Time.get_ticks_usec()
	kicks += 1


func _process(_dt: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	var cam := get_viewport().get_camera_3d()
	var ctr := Vector2(0.5, 0.5)
	if cam != null and world != Vector3.INF and not cam.is_position_behind(world):
		var sp := cam.unproject_position(world)
		ctr = Vector2(clampf(sp.x / maxf(vs.x, 1.0), 0.1, 0.9), clampf(sp.y / maxf(vs.y, 1.0), 0.15, 0.85))
	var now := Time.get_ticks_usec()
	var u := float(now - _hit_us) * 1e-6 if _hit_us >= 0 else -1.0
	var tn := clampf(tension, 0.0, 1.0)
	var zoom := 1.0 + 0.07 * tn
	var chroma := 0.004 * tn
	var wobble := 0.0016 * tn
	var dim := 0.2 * tn
	var mono := 0.0
	var r1 := 0.0
	var a1 := 0.0
	var r2 := 0.0
	var a2 := 0.0
	var ghost := 0.0
	var blur := 0.035 * tn + 0.07 * clampf(surge, 0.0, 1.0)
	var flash := 0.0
	var lines := 0.0
	var ftint := Color.WHITE
	if u >= 0.0:
		if u > LIFE and not keep:
			queue_free()
			return
		var pw := power
		# 视野猛地放大（画面一下子缩小露出更多）→ 弹回来推近 → 晃两下停住
		zoom += -0.17 * pw * exp(-u * 6.5) * cos(u * 24.0)
		chroma += 0.024 * pw * exp(-u * 5.0)
		wobble += 0.006 * pw * exp(-u * 2.2)
		ghost = 0.03 * pw * exp(-u * 2.4)
		blur += 0.16 * pw * exp(-u * 6.0)
		r1 = u * 1.9
		a1 = 0.055 * pw * exp(-u * 3.0)
		var u2 := u - 0.14
		if u2 > 0.0:
			r2 = u2 * 1.6
			a2 = 0.034 * pw * exp(-u2 * 3.4)
		if black:
			# 水墨帧闪三下（第四版，照参考视频：黑白 → 放一帧带色的 → 黑白 → 再放 → 黑白，短）。不再用两色的黑闪和集中线
			if u < 0.07:
				mono = 1.0
			elif u >= 0.11 and u < 0.165:
				mono = 1.0
			elif u >= 0.215 and u < 0.25:
				mono = 0.8
	var live := u >= 0.0 or tn > 0.002 or bars > 0.001 or grade > 0.002 or surge > 0.002
	_rect.visible = live
	if not live:
		return
	_mat.set_shader_parameter("center", ctr)
	_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_mat.set_shader_parameter("zoom", zoom)
	_mat.set_shader_parameter("ripple", r1)
	_mat.set_shader_parameter("ripple_amp", a1)
	_mat.set_shader_parameter("ripple2", r2)
	_mat.set_shader_parameter("ripple2_amp", a2)
	_mat.set_shader_parameter("chroma", chroma)
	_mat.set_shader_parameter("ghost", ghost)
	_mat.set_shader_parameter("ghost_ang", 0.5 + maxf(u, 0.0) * 4.2)
	_mat.set_shader_parameter("wobble", wobble)
	_mat.set_shader_parameter("blur", blur)
	_mat.set_shader_parameter("flash", flash)
	_mat.set_shader_parameter("flash_tint", ftint)
	_mat.set_shader_parameter("lines", lines)
	_mat.set_shader_parameter("mono", mono)
	_mat.set_shader_parameter("grade", clampf(grade, 0.0, 1.0))
	_mat.set_shader_parameter("grade_col", tint)
	_mat.set_shader_parameter("dim", dim)
	_mat.set_shader_parameter("bars", bars)
	_mat.set_shader_parameter("clock", float(now % 60000000) * 1e-6)
