extends Node3D
## 空间跳跃（2026-11-26）：进星球的唯一过渡。先做成实验，用户看了说「这个版本做的好，替换成这个」，之后老的雾茧等过渡代码全删了。
## 第二轮用户要求：黑洞阶段镜头要看得见角色，进洞要有「进去了」的感觉（空间波动等星际穿梭式表现）。
## 用户描述的流程：
##   1 open    到了星球的加载区，前方空间撕开一个黑洞（jump_wormhole），镜头贴到主角肩后，主角摆飞行姿势带着光尾自动冲过去；
##             靠近时洞口迎面胀大吞掉画面，镜头真的穿过洞口那一刻：空间波动在隧道壁上荡开 + 青白闪光 + 视野猛收 + 震屏，隧道先极速再缓下；
##   2 tunnel  进入空间隧道（jump_tunnel：封口长圆筒，挡住外面一切），镜头切到主角斜前方，主角一直固定向前飞——关卡在这期间载入；
##   3 exit    载完：镜头一转拉到主角身后、隧道流速加快、主角往前猛冲；
##   4 flash   闪白，到达正式场景（出生点上空），周围荡开一圈空间波动（jump_ripple）表示急停。
## 挂在 main 下（SpaceJump）；hub_planets 调 open()，main 的 _sky_cover / _sky_arrive 转到 covered() / arrive()。
## 2026-11-30 用户反馈：穿越时常看到关卡布局、关卡名没到就播、穿越中莫名其妙有特效 + 一堆杀怪数值。原因：关卡在隧道期间载入，
## 网页 / 手机版的载入预热（warmup.gd）会在主画面里放一遍所有特效、伤害飘字，还临时换一台广角相机四处扫——原来有黑幕盖着。
## 现在：隧道阶段整屏换成一张「只拍隧道层」的画面（_sub：同一个世界的 SubViewport，相机只看 TUN_BIT 层：隧道 / 尾迹 / 主角），
## 主画面在它下面照常载入、预热，什么都漏不出来；到达闪白那一下撤掉。关卡名题字到了以后重播一遍（_replay_title）。
## 进出空中用 _silent_air（enter_air_combat 会放一圈起飞特效）。黑洞后面加了一节往里收的「喉管」（_throat），洞口里看得见隧道在流。

const WORMHOLE_SHADER := preload("res://shaders/jump_wormhole.gdshader")
const TUNNEL_SHADER := preload("res://shaders/jump_tunnel.gdshader")
const RIPPLE_SHADER := preload("res://shaders/jump_ripple.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const HOLE_D := 90.0           # 黑洞开在前方多远
const HOLE_R := 34.0           # 黑洞半径
const TUN_R := 16.0
const TUN_HALF := 400.0
const MIN_TUNNEL := 2.6        # 隧道里至少待这么久（桌面版载入很快，太短看不出来）
const EXIT_T := 1.1            # 载完后镜头转到身后 + 加速多久
const OPEN_T := 1.3            # 黑洞张开要多久（张开到一半主角开始冲）
const TUN_BIT := 1 << 19       # 隧道层（第 20 层）：隧道 / 尾迹 / 隧道里的波动只在这一层，隧道期间主角的模型也临时加进来
const THROAT_LEN := 150.0      # 黑洞后面那节喉管多长
const TRAIL_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 col : source_color = vec4(0.55, 0.9, 1.0, 1.0);
uniform float power = 1.0;
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float body = (1.0 - smoothstep(0.0, 1.0, x)) * (1.0 - UV.y);
	float core = (1.0 - smoothstep(0.0, 0.25, x)) * (1.0 - UV.y * 0.7);
	ALBEDO = (col.rgb * body + vec3(1.0) * core * 0.8) * power;
}
"""

var main: Node = null
var player: Player
var cam: CameraRig
var phase := ""                # "" / open / tunnel / exit
var _t := 0.0
var _hole: MeshInstance3D
var _hole_mat: ShaderMaterial
var _tunnel: MeshInstance3D
var _tun_mat: ShaderMaterial
var _flow := 0.0
var _speed := 1.0              # 隧道流速
var _fwd := Vector3.FORWARD    # 进黑洞时的方向（open 阶段）
var _yaw := 0.0                # 隧道里的朝向（水平）
var _hole_pos := Vector3.ZERO
var _fly := 0.0
var _tunnel_t0 := 0
var _flash: ColorRect
var _cam_mix := 0.0            # 0 = 斜前方，1 = 身后
var _swing := false            # 刚进隧道：镜头从身后绕到斜前方
var _trail: MeshInstance3D     # 隧道里主角身后的一道光（光盾的尾迹）
var _trail_mat: ShaderMaterial
var _vis_rot := Vector3.ZERO   # 主角模型原来的旋转（隧道里前倾成飞行姿势，到了还原）
var _leaning := false
var _engulf := 0.0             # 洞口迎面胀大的程度（0..1）
var _hole_r := HOLE_R          # 这次的黑洞半径（open_at 给的；open 用 HOLE_R）
var _eng_d := 40.0             # 离洞口多远起开始胀大吞画面（open_at：人本来就离得近，从人所在的地方起算）
var _throat: MeshInstance3D    # 黑洞后面往里收的一节管子（内壁是隧道流光）
var _sub: SubViewport          # 隧道画面（只拍 TUN_BIT 层）
var _scam: Camera3D
var _ov: CanvasLayer           # 盖住主画面的那层（显示 _sub）
var _vis_layers := {}          # 主角各个模型原来的 layers（隧道期间加上 TUN_BIT）


func _ready() -> void:
	process_priority = 900
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 黑洞
	_hole = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * 2.0
	_hole.mesh = qm
	_hole_mat = ShaderMaterial.new()
	_hole_mat.shader = WORMHOLE_SHADER
	_hole_mat.set_shader_parameter("noise_tex", NOISE)
	_hole.material_override = _hole_mat
	_hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole.top_level = true
	_hole.extra_cull_margin = 200.0
	add_child(_hole)
	# 隧道
	_tunnel = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = TUN_R
	cm.bottom_radius = TUN_R
	cm.height = TUN_HALF * 2.0
	cm.radial_segments = 48
	cm.rings = 8
	_tunnel.mesh = cm
	_tun_mat = ShaderMaterial.new()
	_tun_mat.shader = TUNNEL_SHADER
	_tun_mat.set_shader_parameter("noise_tex", NOISE)
	_tun_mat.set_shader_parameter("half_len", TUN_HALF)
	_tun_mat.set_shader_parameter("radius", TUN_R)
	_tunnel.material_override = _tun_mat
	_tunnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tunnel.top_level = true
	_tunnel.extra_cull_margin = 1000.0
	_tunnel.layers = TUN_BIT
	add_child(_tunnel)
	# 喉管：黑洞后面一节越往里越细的管子，内壁同样是隧道流光（另一份材质，流速 / 长度各自设）
	_throat = MeshInstance3D.new()
	var thm := CylinderMesh.new()
	thm.top_radius = HOLE_R * 0.12
	thm.bottom_radius = HOLE_R * 0.42
	thm.height = THROAT_LEN
	thm.radial_segments = 40
	thm.rings = 6
	thm.cap_bottom = false
	_throat.mesh = thm
	var thmat := ShaderMaterial.new()
	thmat.shader = TUNNEL_SHADER
	thmat.set_shader_parameter("noise_tex", NOISE)
	thmat.set_shader_parameter("half_len", THROAT_LEN * 0.5)
	thmat.set_shader_parameter("radius", HOLE_R * 0.12)
	_throat.material_override = thmat
	_throat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_throat.top_level = true
	_throat.extra_cull_margin = 200.0
	add_child(_throat)
	# 光盾尾迹：一张沿前进方向拉长的加色面片
	_trail = MeshInstance3D.new()
	var tq := QuadMesh.new()
	tq.size = Vector2(2.6, 26.0)
	_trail.mesh = tq
	var tsh := Shader.new()
	tsh.code = TRAIL_SHADER_CODE
	_trail_mat = ShaderMaterial.new()
	_trail_mat.shader = tsh
	_trail.material_override = _trail_mat
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.top_level = true
	_trail.layers = 1 | TUN_BIT     # 开洞时在主画面、隧道里在隧道画面
	add_child(_trail)
	# 隧道画面：同一个世界，相机只拍隧道层；隧道阶段把它整屏铺在主画面上面
	_sub = SubViewport.new()
	_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sub.transparent_bg = false
	add_child(_sub)
	_scam = Camera3D.new()
	_scam.cull_mask = TUN_BIT
	_scam.current = true
	_sub.add_child(_scam)
	_ov = CanvasLayer.new()
	_ov.layer = 57                   # 盖过所有界面（伤害飘字 3、HUD 10~12、触屏按钮……），在闪白 58 和载入字 60 下面
	_ov.visible = false
	add_child(_ov)
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_STOP
	tr.texture = _sub.get_texture()
	_ov.add_child(tr)
	# 闪白（用户点名要的，只在到达那一下）
	var cl := CanvasLayer.new()
	cl.layer = 58
	add_child(cl)
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cl.add_child(_flash)
	# 预热：开机时把黑洞 / 隧道 / 尾迹 / 空间波动都真的放进镜头里画几帧（缩成远处一个点，看不出来）。
	# 原来摆在原点、不在镜头里——没画到就不会编着色器，第一次进洞那几帧黑洞还没编好，前面看到的就是星球本身
	await get_tree().process_frame
	_prime_draw(true)
	for _i in 4:
		await get_tree().process_frame
	_prime_draw(false)
	if cam != null:
		_ripple(cam.cam.global_position - cam.cam.global_basis.z * 6.0, 0.5, 0.6, 0.15)


func _prime_draw(on: bool) -> void:
	if cam == null:
		return
	if on:
		var c := cam.cam.global_transform
		var at := c.origin - c.basis.z * 40.0
		_hole.global_position = at
		_hole.scale = Vector3.ONE * 0.05
		_hole_mat.set_shader_parameter("open", 0.02)
		_tunnel.global_transform = Transform3D(Basis().scaled(Vector3.ONE * 0.0005), at)
		_throat.global_transform = Transform3D(Basis().scaled(Vector3.ONE * 0.001), at)
		_trail.global_transform = Transform3D(Basis().scaled(Vector3.ONE * 0.002), at)
	_hole.visible = on
	_tunnel.visible = on
	_throat.visible = on
	_trail.visible = on
	_tunnel.layers = (1 | TUN_BIT) if on else TUN_BIT      # 预热时主相机也得画到它
	if not on:
		_hole.scale = Vector3.ONE


func busy() -> bool:
	return phase != ""


## 开黑洞：dir = 朝哪颗星飞（黑洞开在主角前方 HOLE_D 米）
func open(dir: Vector3, atm: Color) -> void:
	phase = "open"
	_engulf = 0.0
	_hole_r = HOLE_R
	_eng_d = 40.0
	_t = 0.0
	_fwd = dir.normalized()
	_hole_pos = player.global_position + _fwd * HOLE_D
	_hole.global_position = _hole_pos
	_hole.scale = Vector3.ONE * HOLE_R
	# 喉管：本地 +Y 指向远处（细的那头、亮），粗口贴着洞口
	var tx := _fwd.cross(Vector3.UP)
	if tx.length() < 0.1:
		tx = Vector3.RIGHT
	tx = tx.normalized()
	_throat.global_transform = Transform3D(Basis(tx, _fwd, tx.cross(_fwd).normalized()), _hole_pos + _fwd * (THROAT_LEN * 0.5 + 2.0))
	_throat.scale = Vector3.ONE * 0.01
	_throat.visible = true
	_hole_mat.set_shader_parameter("solid", 0.0)
	_hole.visible = true
	_hole_mat.set_shader_parameter("col_a", atm.lerp(Color(0.42, 0.78, 1.0), 0.6))
	_fly = maxf(player.velocity.length(), 20.0)
	_show_body()
	_silent_air()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	_yaw = cam.yaw
	_hole_mat.set_shader_parameter("open", 0.0)
	player.face_now(atan2(-_fwd.x, -_fwd.z))
	_lean(true, clampf(1.45 - asin(clampf(_fwd.y, -1.0, 1.0)), 0.25, 1.45))     # 身体顺着往洞里冲的方向
	_trail.visible = true
	_place_trail(_fwd)
	cam.cine_fov = 70.0
	cam.cine_xf = _open_cam_xf()
	cam.cine_k = 1.0


## 2026-12-03 万仙乱斗（scripts/brawl/brawl_gate.gd）：黑洞已经摆在场景里（主城青龙擂外那一个）——不在前方新开，
## 直接拿它的位置 / 半径接着走「冲进去 → 隧道」这一段（洞口一开始就是张开的，主角马上起飞）
func open_at(pos: Vector3, r: float, atm: Color) -> void:
	var d := pos - player.global_position
	open(d if d.length() > 0.5 else -player.global_basis.z, atm)
	_hole_pos = pos
	_hole.global_position = pos
	_hole.scale = Vector3.ONE * r
	_hole_r = r
	_eng_d = clampf(d.length(), 6.0, 40.0)
	var tx := _fwd.cross(Vector3.UP)
	tx = tx.normalized() if tx.length() > 0.1 else Vector3.RIGHT
	_throat.global_transform = Transform3D(Basis(tx, _fwd, tx.cross(_fwd).normalized()), _hole_pos + _fwd * (THROAT_LEN * 0.5 + 2.0))
	_throat.scale = Vector3.ONE * 0.01
	_t = OPEN_T * 0.7      # 洞早就开着：跳过张开那一段，直接冲


## 开黑洞时的镜头：贴在主角肩后（角色在画面下方占得够大），看向黑洞
func _open_cam_xf() -> Transform3D:
	var p := player.global_position + Vector3(0.0, 0.9, 0.0)
	var side := _fwd.cross(Vector3.UP)
	if side.length() < 0.1:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(_fwd).normalized()
	var eye := p - _fwd * 3.0 + up * 0.95 + side * 0.75     # 角色是 Q 版小人：贴近一点才在画面里占得住
	var look := p + _fwd * 30.0 + up * 2.2
	return Transform3D(Basis.looking_at(look - eye, up), eye)


## 现出人形：遁光（结丹起高速飞行）时主角化作一柄光剑、人形是隐掉的（player._morph = 1）。
## 跳跃期间主角停着处理，不现形的话整段隧道里都看不见角色——这里收掉遁光、直接把人形 / 光剑的过渡推到底
func _show_body() -> void:
	if player.has_method("_set_dun"):
		player.call("_set_dun", false)
	if player.has_method("_update_morph"):
		player.call("_update_morph", 10.0)
	var v: Node3D = player.get("visual")
	if v != null:
		v.visible = true
	# 化剑时身形是收细拉长的（_update_visuals 每帧按 _morph 缩放 body_root，主角停着处理就不会缩回来）
	var br: Node3D = player.get("body_root")
	if br != null:
		br.scale = Vector3.ONE


## 黑洞吞画面时把主城头顶的星球藏掉（不然洞口边上 / 透过半透明的涡旋还看得见星球本体）；回主城时 hub_planets.on_hub_active 再显示
func _hide_planets() -> void:
	var hub: Node = main.get("hub") if main != null else null
	var pl: Node3D = hub.get("planets") if hub != null else null
	if pl != null and pl.visible:
		pl.visible = false


## 进不去（匹配失败等）：收掉
func abort() -> void:
	phase = ""
	var hub: Node = main.get("hub") if main != null else null
	var pl: Node3D = hub.get("planets") if hub != null else null
	if pl != null:
		pl.visible = true
	_hole.visible = false
	_throat.visible = false
	_tunnel.visible = false
	_trail.visible = false
	_show_tunnel_view(false)
	_lean(false)
	cam.cine_k = 0.0
	player.process_mode = Node.PROCESS_MODE_INHERIT


## 进 / 出空中不放起飞特效（enter_air_combat 会放一圈起飞环 + 闪光 + 震屏，穿越中莫名其妙冒出来）
func _silent_air() -> void:
	if player.st == Player.St.AIR:
		return
	player.st = Player.St.AIR
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	player.set("_air_t", Player.AIR_RISE)
	player.velocity = Vector3.ZERO


## 隧道画面开 / 关：开的时候主角的模型临时加进隧道层（隧道相机只拍这一层），关的时候还原
func _show_tunnel_view(on: bool) -> void:
	if on == _ov.visible:
		return
	if on:
		_vis_layers.clear()
		_tag_layers(player, true)
		_sub.world_3d = get_viewport().world_3d
		_sub.size = get_viewport().get_visible_rect().size
		_sub.scaling_3d_scale = get_viewport().scaling_3d_scale
		_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_sync_tunnel_cam()
	else:
		_tag_layers(player, false)
		_vis_layers.clear()
		_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ov.visible = on


func _tag_layers(n: Node, on: bool) -> void:
	var vi := n as VisualInstance3D
	if vi != null:
		if on:
			_vis_layers[vi] = vi.layers
			vi.layers = vi.layers | TUN_BIT
		elif _vis_layers.has(vi) and is_instance_valid(vi):
			vi.layers = int(_vis_layers[vi])
	for c in n.get_children():
		_tag_layers(c, on)


func _sync_tunnel_cam() -> void:
	_scam.global_transform = cam.cam.global_transform
	_scam.fov = cam.cam.fov
	_scam.near = cam.cam.near
	_scam.far = cam.cam.far
	var vs := get_viewport().get_visible_rect().size
	if Vector2i(vs) != _sub.size:
		_sub.size = vs


## 收掉屏幕上还在飘的伤害数字（dmg_pop.gd 挂在根节点下的那层）：隧道期间关卡里冒出来的不带到落地
func _clear_dmg_pops() -> void:
	var dp: Node = get_tree().root.get_node_or_null("DmgPop")
	if dp == null or not dp.has_method("_recycle") or not (dp.get("_live") is Array):
		return
	for i in range((dp.get("_live") as Array).size() - 1, -1, -1):
		dp.call("_recycle", i)


## 关卡名题字（raid_manager 建的时候就播了，那会儿还在隧道里）：到了以后重播一遍
func _replay_title() -> void:
	var lv: Variant = main.get("level") if main != null else null
	if lv == null or not is_instance_valid(lv):
		return
	var rd: Variant = (lv as Object).get("raid")
	if rd == null or not is_instance_valid(rd):
		return
	var hud: Variant = (rd as Object).get("hud")
	if hud == null or not is_instance_valid(hud):
		return
	var tf: Variant = (hud as Object).get("_title_fx")
	if tf == null or not is_instance_valid(tf) or str((tf as Object).get("_text")) == "":
		return
	(tf as Object).call("show_realm", str(tf.get("_text")), tf.get("_col"), str(tf.get("_sub")), str(tf.get("_seal")))


## 隧道里主角模型前倾成飞行姿势（主角停着处理，模型不会自己转回来）；到了还原
func _lean(on: bool, amount := 1.15) -> void:
	var v: Node3D = player.get("visual")
	if v == null:
		return
	if on and _leaning:
		v.rotation.x = _vis_rot.x - amount
	elif on and not _leaning:
		_vis_rot = v.rotation
		v.rotation.x = _vis_rot.x - amount
		_leaning = true
	elif not on and _leaning:
		v.rotation = _vis_rot
		_leaning = false


## 主角已经在隧道里（main 这时才换图）
func covered() -> bool:
	return phase == "tunnel"


func _enter_tunnel() -> void:
	phase = "tunnel"
	_tunnel_t0 = Time.get_ticks_msec()
	_hole.visible = false
	_throat.visible = false
	_tunnel.visible = true
	_trail.visible = true
	_show_body()
	_lean(true, 1.15)
	# 进洞那一下：隧道先极速、镜头从身后起（穿过洞口的延续）再慢慢绕到斜前方；视野猛收、震屏、青白闪光、空间波动在隧道壁上荡开
	_speed = 7.0
	_cam_mix = 1.0
	_swing = true
	_yaw = cam.yaw
	cam.cine_fov = 118.0
	cam.cine_k = 1.0
	_place_tunnel()
	cam.cine_xf = _cam_xf()
	cam.add_trauma(0.4)
	_pulse(0.8, 0.04, 0.45, Color(0.82, 0.95, 1.0))
	_ripple(player.global_position + Vector3(0.0, 0.9, 0.0), 1.5, 26.0, 0.8, TUN_BIT)
	_ripple(player.global_position + Vector3(0.0, 0.9, 0.0) + Vector3.FORWARD.rotated(Vector3.UP, _yaw) * 10.0, 1.0, 20.0, 1.0, TUN_BIT)
	_show_tunnel_view(true)


## 关卡载完、主角已经在出生点上空：至少在隧道里待够 MIN_TUNNEL，镜头转到身后加速，闪白到达，空间波动
func arrive() -> void:
	if phase != "tunnel":
		return
	var lv: Variant = main.get("level") if main != null else null
	if lv != null and (lv as Object).has_method("spawn_yaw"):
		_yaw = float(lv.call("spawn_yaw"))
	player.process_mode = Node.PROCESS_MODE_DISABLED
	while (Time.get_ticks_msec() - _tunnel_t0) / 1000.0 < MIN_TUNNEL:
		await get_tree().process_frame
	phase = "exit"
	_t = 0.0
	while _t < EXIT_T:
		await get_tree().process_frame
	# 闪白：白满的那一刻撤隧道、镜头回到正常跟随
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 1.0, 0.1)
	await tw.finished
	phase = ""
	_tunnel.visible = false
	_trail.visible = false
	_show_tunnel_view(false)
	_clear_dmg_pops()
	_lean(false)
	cam.cine_k = 0.0
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.face_now(_yaw)
	cam.snap(_yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	_silent_air()
	player.velocity = Vector3.ZERO
	_replay_title()
	cam.add_trauma(0.45)
	_ripple(player.global_position + Vector3(0.0, 1.0, 0.0), 3.0, 46.0, 1.2)
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_flash, "color:a", 0.0, 0.55).set_ease(Tween.EASE_OUT)
	await tw2.finished


func _pulse(a: float, t_in: float, t_out: float, col := Color.WHITE) -> void:
	_flash.color = Color(col.r, col.g, col.b, _flash.color.a)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", a, t_in)
	tw.tween_property(_flash, "color:a", 0.0, t_out)


## 空间波动：一圈朝向镜头往外扩的光环（半径 r0 → r1，dur 秒散完）
func _ripple(at: Vector3, r0: float, r1: float, dur: float, layer := 1) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * 2.0       # 光环面片（朝向镜头），半边长 = 1 × 缩放
	mi.mesh = qm
	mi.extra_cull_margin = 60.0
	mi.layers = layer
	var m := ShaderMaterial.new()
	m.shader = RIPPLE_SHADER
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = at
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * r1, dur).from(Vector3.ONE * r0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("age", v), 0.0, 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)


func _tun_basis() -> Basis:
	var f := Vector3.FORWARD.rotated(Vector3.UP, _yaw)
	var x := f.cross(Vector3.UP).normalized()
	var z := x.cross(f).normalized()
	return Basis(x, f, z)       # 圆筒本地 Y = 前进方向


func _place_tunnel() -> void:
	_tunnel.global_transform = Transform3D(_tun_basis(), player.global_position + Vector3(0.0, 0.8, 0.0))
	_place_trail(Vector3.FORWARD.rotated(Vector3.UP, _yaw))


## 光盾尾迹：面片本地 Y 沿前进方向往后拉，平面尽量朝上（从斜前方 / 身后都看得见）
func _place_trail(f: Vector3) -> void:
	f = f.normalized()
	var x := f.cross(Vector3.UP)
	if x.length() < 0.1:
		x = Vector3.RIGHT
	x = x.normalized()
	var b := Basis(x, -f, x.cross(-f).normalized())
	_trail.global_transform = Transform3D(b, player.global_position + Vector3(0.0, 0.9, 0.0) - f * 13.5)
	_trail_mat.set_shader_parameter("power", minf(0.9 + 0.25 * sin(_flow * 40.0) + 0.2 * (_speed - 1.0), 2.0))


func _cam_xf() -> Transform3D:
	var p := player.global_position + Vector3(0.0, 0.9, 0.0)
	var f := Vector3.FORWARD.rotated(Vector3.UP, _yaw)
	var r := f.cross(Vector3.UP).normalized()
	var e := _cam_mix * _cam_mix * (3.0 - 2.0 * _cam_mix)
	# 斜前方回看主角 → 身后看向前方
	var front := p + f * 3.9 + r * 2.1 + Vector3.UP * 0.7
	var back := p - f * 4.2 + Vector3.UP * 1.2
	var eye := front.lerp(back, e)
	var look := p.lerp(p + f * 40.0, e)
	# 高速的轻微抖动
	var sh := Vector3(sin(_flow * 37.0), cos(_flow * 29.0), 0.0) * 0.06 * _speed
	return Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye + sh)


func _process(dt: float) -> void:
	if phase == "":
		return
	var step := minf(dt, 0.1)
	_t += step
	match phase:
		"open":
			# 黑洞张开，主角加速飞过去
			var o := clampf(_t / OPEN_T, 0.0, 1.0)
			var oe := 1.0 - pow(1.0 - o, 3.0)
			_hole_mat.set_shader_parameter("open", oe)
			_throat.scale = Vector3(maxf(oe, 0.01), 1.0, maxf(oe, 0.01))      # 只放大口径，长度不变
			(_throat.material_override as ShaderMaterial).set_shader_parameter("flow", _flow)
			cam.cine_xf = _open_cam_xf()      # 紧跟（平滑会被高速甩在后面，角色就成了远处一个点）
			_flow += step * 0.8
			_place_trail(_fwd)
			if _t > OPEN_T * 0.7:
				# 顺着进洞方向一路冲过去（穿过洞口、镜头也穿过去才算进去）
				_fly = minf(_fly + step * 170.0, 170.0)
				player.global_position += _fwd * _fly * step
				player.velocity = _fwd * _fly
				var along := (player.global_position - _hole_pos).dot(_fwd)     # 主角过了洞口多少（负 = 还没到）
				# 离洞口 40 米起洞口迎面胀大，吞掉画面
				_engulf = clampf((along + _eng_d) / _eng_d, 0.0, 1.0)
				var gk := lerpf(1.0, 2.8, _engulf * _engulf)
				_hole.scale = Vector3.ONE * _hole_r * gk
				_throat.scale = Vector3(oe * gk, 1.0, oe * gk)       # 喉管口跟着洞口一起胀
				_hole_mat.set_shader_parameter("solid", _engulf)
				if _engulf > 0.25:
					_hide_planets()
				if along > 5.0:          # 镜头在主角身后约 5 米：这时镜头刚好穿过洞口
					_enter_tunnel()
					return
			cam.cine_fov = lerpf(70.0, 92.0, clampf((_t - OPEN_T * 0.7) / 1.2, 0.0, 1.0))
		"tunnel", "exit":
			if phase == "exit":
				_swing = false
				_cam_mix = minf(_cam_mix + step / (EXIT_T * 0.8), 1.0)
				_speed = lerpf(_speed, 4.0, 1.0 - exp(-3.0 * step))
				cam.cine_fov = lerpf(cam.cine_fov, 96.0, 1.0 - exp(-3.0 * step))
			else:
				# 刚进来：极速慢慢缓到巡航，视野从猛收回到 72，镜头从身后绕到斜前方
				_speed = lerpf(_speed, 1.0, 1.0 - exp(-1.8 * step))
				cam.cine_fov = lerpf(cam.cine_fov, 72.0, 1.0 - exp(-3.5 * step))
				if _swing:
					_cam_mix = maxf(_cam_mix - step / 1.3, 0.0)
					if _cam_mix <= 0.0:
						_swing = false
			_flow += step * 0.35 * _speed
			_tun_mat.set_shader_parameter("flow", _flow)
			player.face_now(_yaw)
			_place_tunnel()
			cam.cine_xf = _cam_xf()
			if _ov.visible:
				_sync_tunnel_cam()
