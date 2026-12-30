extends Node
## boss_kit：首领打完把场景放回去的演出（2026-12-15，从金门大桥的 sf_boss/se_restore.gd 抽出来做成通用的；负责人：「给涉谷，京东塔，当boss打完后，
## 场景中破坏的场景，要重新恢复，金门大桥已经做了一个，复用的撤离时的消融，看一下场景复原这个是否做成了通用的机制，接入一下」）。
## 用它的：涩谷 city_boss/cb_director.gd、东京铁塔 tt_boss/tb_director.gd（都走下面的 after_fight），金门大桥 sf_boss/se_director.gd（自己管时机，直接建节点）。
##
## 新关卡接入 = 导演的 _on_won() 里一句：
##     Restore.after_fight(self, {"center": 场中, "near": 多近才演, "apply": 把场景放回去的函数, "after": 放回去以后干什么（爆遗藏）})
##   apply 由关卡出（例 level.dk_reset()）：要能一帧做完、没坏过的时候是空操作。
##   遗藏放在 after 里：先掉再复原的话，长回来的楼会把地上的东西埋进去。
##   人不在跟前 / 倒下了就不演，到点直接 apply。联机：每台机器各演各的、各放各的（打碎也是各算各的，Boss 倒下那一刻大家都收得到）。
##
## 画面用的就是撤离那两份着色器（shaders/extract_dissolve.gdshader 读深度的消融面片 + shaders/extract_glitch.gdshader 屏幕闪烁），时间线倒过来多走一程：
##   0    ~ T_OUT0   信号干扰式地闪
##   T_OUT0 ~ T_OUT1 场景由远及近碎成方块消掉，一直消到主角身后 —— 主角和脚边那一小圈留着（撤离是连人一起没，这里人还在）
##   T_OUT1 ~ T_IN0  四周只剩虚空：这一下真的把场景 / 碰撞放回去（apply）
##   T_IN0 ~ T_IN1   由近及远一块块拼回来，拼到天边
## 全程主角能动，不锁操作。按真实时间走。故意不写 class_name。

const SELF_PATH := "res://scripts/boss_kit/bk_restore.gd"
const DELAY := 3.6                # 首领倒下多久开始（先让「击破」大字播一会儿）
const NEAR := 260.0               # 人离场中这么近才演

const DISSOLVE := preload("res://shaders/extract_dissolve.gdshader")
const GLITCH := preload("res://shaders/extract_glitch.gdshader")
const Sfx := preload("res://scripts/sfx.gd")

const T_OUT0 := 0.7
const T_OUT1 := 2.1
const T_IN0 := 2.75
const T_IN1 := 4.7
const FAR := 900.0
const TINTS := [Vector3(0.76, 0.78, 1.34), Vector3(0.86, 1.22, 0.92), Vector3(1.14, 0.84, 1.24), Vector3.ONE]

signal done

var cam: Node3D = null            # CameraRig
var player: Node3D = null
var level: Node = null            # 给了的话：正在退出这关（回主城）时不再 apply
var apply := Callable()           # 虚空里叫一次：把场景放回去
var t := 0.0
var applied := false

var _c3: Camera3D
var _quad: MeshInstance3D
var _dm: ShaderMaterial
var _layer: CanvasLayer
var _gm: ShaderMaterial
var _seed_t := 0.0
var _burst_at := 0.0
var _burst_end := -1.0
var _tint := Vector3.ONE
var _s1 := false
var _s2 := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_c3 = get_viewport().get_camera_3d()
	if _c3 == null:
		_finish()
		return
	_dm = ShaderMaterial.new()
	_dm.shader = DISSOLVE
	_dm.render_priority = Material.RENDER_PRIORITY_MAX
	_dm.set_shader_parameter("front", 1000000.0)
	_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	_quad.mesh = qm
	_quad.material_override = _dm
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 16384.0
	_quad.position = Vector3(0.0, 0.0, -1.0)
	_c3.add_child(_quad)
	_layer = CanvasLayer.new()
	_layer.layer = 3                  # 在血条 / 按钮底下：只闪画面，不闪界面
	_layer.visible = false
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gm = ShaderMaterial.new()
	_gm.shader = GLITCH
	r.material = _gm
	_layer.add_child(r)
	add_child(_layer)
	Sfx.play("extract_glitch", -3.0)


func _exit_tree() -> void:
	if is_instance_valid(_quad):
		_quad.queue_free()
	if not applied and apply.is_valid() and not _leaving():
		applied = true
		apply.call()


## 关卡正在删（回主城）：没必要再复原，子节点也加不进去了
func _leaving() -> bool:
	return level != null and (not is_instance_valid(level) or level.is_queued_for_deletion() or not level.is_inside_tree())


func _finish() -> void:
	if not applied and apply.is_valid():
		applied = true
		apply.call()
	done.emit()
	queue_free()


## 消到哪儿为止：镜头到主角再往后几米
func _near() -> float:
	if player == null or not is_instance_valid(player) or not is_instance_valid(_c3):
		return 9.0
	return clampf(_c3.global_position.distance_to(player.global_position) * 1.55 + 2.5, 6.0, 40.0)


func _process(dt0: float) -> void:
	if _c3 == null or not is_instance_valid(_c3):
		_finish()
		return
	var dt := clampf(dt0 / maxf(Engine.time_scale, 0.05), 0.0, 0.1)
	t += dt
	_tick_glitch(dt)
	_dm.set_shader_parameter("tm", t)
	var front := 1000000.0
	if t >= T_OUT0:
		if not _s1:
			_s1 = true
			Sfx.play("extract_dissolve", -2.0)
		var n := _near()
		if t < T_OUT1:
			var u := (t - T_OUT0) / (T_OUT1 - T_OUT0)
			front = FAR * pow(n / FAR, 1.0 - pow(1.0 - u, 1.6))
		elif t < T_IN0:
			front = n
		else:
			if not _s2:
				_s2 = true
				Sfx.play("ascend", -2.0, 0.9)
			var u2 := clampf((t - T_IN0) / (T_IN1 - T_IN0), 0.0, 1.0)
			front = n * pow(FAR * 1.8 / n, pow(u2, 1.3))
	_dm.set_shader_parameter("front", front)
	_dm.set_shader_parameter("void_k", clampf((t - T_OUT1 + 0.3) / 0.5, 0.0, 1.0))
	if t >= T_OUT1 + 0.3 and not applied:
		applied = true
		if apply.is_valid():
			apply.call()
	if t >= T_IN1:
		_finish()


func _tick_glitch(dt: float) -> void:
	var env := 1.0 - clampf((t - T_OUT1) / 0.3, 0.0, 1.0)
	if t > T_IN0 and t < T_IN1:
		env = 0.45 * (1.0 - (t - T_IN0) / (T_IN1 - T_IN0))
	_layer.visible = env > 0.01
	if not _layer.visible:
		return
	if t >= _burst_at and t > _burst_end:
		_burst_end = t + randf_range(0.06, 0.15)
		_burst_at = _burst_end + randf_range(0.12, 0.38)
		_tint = TINTS[randi() % TINTS.size()]
	var hot := t <= _burst_end
	_seed_t -= dt
	if _seed_t <= 0.0:
		_seed_t = 1.0 / 15.0
		_gm.set_shader_parameter("seed", randf())
	_gm.set_shader_parameter("amt", (randf_range(0.5, 1.0) if hot else 0.3) * env)
	_gm.set_shader_parameter("tear", (0.8 if hot else 0.2) * env)
	_gm.set_shader_parameter("bright", lerpf(1.0, randf_range(0.82, 1.2) if hot else 1.0, env))
	_gm.set_shader_parameter("tint", Vector3.ONE.lerp(_tint if hot else Vector3.ONE, env))


# ====================================================================
# 接入用
# ====================================================================

## 首领倒下后调一次：等 DELAY 秒 → 演（或直接放回去）→ after。dir = 导演（bk_director 的子类，读它的 level / player / cam / boss）
static func after_fight(dir: Node, o: Dictionary) -> void:
	await dir.get_tree().create_timer(float(o.get("delay", DELAY)), true, false, true).timeout
	if not is_instance_valid(dir) or not dir.is_inside_tree():
		return
	play(dir, o)


## 现在就来一遍。返回演出节点；不演（人远 / 倒下了 / show = false）直接放回去，返回 null
static func play(dir: Node, o: Dictionary) -> Node:
	var lv: Node = dir.get("level")
	var pl: Node3D = dir.get("player")
	var back: Callable = o["apply"]
	var after: Callable = o.get("after", Callable())
	var put := func() -> void:
		_clear_boss(dir)
		back.call()
		unstick(lv, pl)
		_lift_drops(lv)
	var c: Vector3 = o.get("center", Vector3.ZERO)
	var see := bool(o.get("show", true)) and pl != null and is_instance_valid(pl) and not bool(pl.get("dead")) \
			and Vector2(pl.global_position.x - c.x, pl.global_position.z - c.z).length() < float(o.get("near", NEAR))
	print("[restore] 场景复原（%s）" % ("演" if see else "不在跟前，直接放回去"))
	if not see:
		put.call()
		if after.is_valid():
			after.call()
		return null
	var n: Node = (load(SELF_PATH) as GDScript).new()
	n.name = "Restore"
	n.set("level", lv)
	n.set("player", pl)
	n.set("cam", dir.get("cam"))
	n.set("apply", put)
	if after.is_valid():
		n.connect("done", after)
	dir.add_child(n)
	return n


## 倒下的首领（碎晶 / 尸身 / 挂在它底下的特效）跟着场景一起收掉
static func _clear_boss(dir: Node) -> void:
	var b: Variant = dir.get("boss")
	if b != null and is_instance_valid(b) and not bool((b as Node).call("alive")):
		(b as Node).queue_free()
		dir.set("boss", null)


static func _free_at(lv: Node, p: Vector3) -> bool:
	for h: float in [0.35, 1.0, 1.8]:
		if bool(lv.call("solid_at", p + Vector3.UP * h)):
			return false
	return true


## 离 p 最近的露天空地（水平 r_max 米内；找不到返回 INF）
static func open_near(lv: Node, p: Vector3, r_max := 70.0) -> Vector3:
	var r := 0.0
	while r <= r_max:
		var n := 1 if r == 0.0 else clampi(int(r * 1.6), 8, 28)
		for k in n:
			var a := TAU * float(k) / float(n)
			var x := p.x + sin(a) * r
			var z := p.z + cos(a) * r
			var g := float(lv.call("ground", x, z)) if lv.has_method("ground") else float(lv.call("floor_at", x, z, p.y + 1.0))
			var q := Vector3(x, float(lv.call("floor_at", x, z, g + 1.0)) + 0.05, z)
			if q.y - g < 0.8 and float(lv.call("floor_at", x, z)) - g < 0.8 and _free_at(lv, q):
				return q
		r += 2.0
	return Vector3.INF


## 楼长回来把人包在里面了：在空中的平移到最近的空处，站着的放到最近的露天空地
static func unstick(lv: Node, pl: Node3D) -> void:
	if pl == null or not is_instance_valid(pl) or _free_at(lv, pl.global_position):
		return
	var p := pl.global_position
	var to := Vector3.INF
	if p.y - float(lv.call("ground", p.x, p.z)) > 4.0:
		var r := 2.0
		while r <= 40.0 and not to.is_finite():
			for k in 16:
				var q := p + Vector3(sin(TAU * float(k) / 16.0), 0.0, cos(TAU * float(k) / 16.0)) * r
				if _free_at(lv, q):
					to = q
					break
			r += 2.0
	if not to.is_finite():
		to = open_near(lv, p)
	if not to.is_finite():
		to = Vector3(p.x, float(lv.call("floor_at", p.x, p.z)) + 0.1, p.z)      # 实在没有：站到它头顶上
	pl.global_position = to
	pl.set("velocity", Vector3.ZERO)
	print("[restore] 主角在长回来的楼里，挪到 ", to.round())


## 地上的掉落物也一样：埋进楼里的挪到最近的空地
static func _lift_drops(lv: Node) -> void:
	var raid: Variant = lv.get("raid")
	if raid == null or not is_instance_valid(raid) or (raid as Node).get("_pickups") == null:
		return
	for pk: Variant in (raid as Node).get("_pickups"):
		# 退场补做复原时，掉落表里可能还留着已经离树的节点，此时读取全局变换会报错并误查原点。
		if not is_instance_valid(pk) or not (pk as Node3D).is_inside_tree():
			continue
		if bool(lv.call("solid_at", (pk as Node3D).global_position + Vector3.UP * 0.6)):
			var q := open_near(lv, (pk as Node3D).global_position)
			if q.is_finite():
				(pk as Node3D).global_position = q
