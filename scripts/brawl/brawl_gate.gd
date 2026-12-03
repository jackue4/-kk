extends Node3D
## 万仙乱斗（2026-12-03）：场景里悬着的黑洞（shaders/brawl_gate.gdshader）+ 上面的名字。
## 两处用：主城青龙擂外（入口，hub_hall.gd 建）——主角走 / 飞进去 = 空间跳跃（space_jump.open_at 接着这个黑洞冲进去）→ main.enter_brawl()；
##         斗法场出生点身后（回主城，brawl_level.gd 建）—— 进去 = level.exit_requested。
## 用户：「场景入口放在斗法台，用一个黑洞示意，玩家穿越黑洞来到斗法台」

const SHADER := preload("res://shaders/brawl_gate.gdshader")
const Profile := preload("res://scripts/raid_profile.gd")
const NOISE := preload("res://fx/cine/cine_noise.png")

var r := 7.0                     # 黑洞半径（画面上光子环以外那一圈吸积盘的外沿）
var title := "万仙斗法场"
var sub := "穿过黑洞 · 入场斗法"
var font: Font
var player: Player
var on_enter: Callable           # 主角钻进去时调（返回 bool：false = 这会儿进不去）
var col_a := Color(0.55, 0.42, 1.0)
var col_b := Color(1.0, 0.78, 0.48)
var armed := true
var _hole: MeshInstance3D
var _mat: ShaderMaterial
var _label: Label3D
var _sub: Label3D
var _t := 0.0
var _cool := 0.0


func _ready() -> void:
	_hole = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * 2.0
	_hole.mesh = qm
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("noise_tex", NOISE)
	_mat.set_shader_parameter("col_a", col_a)
	_mat.set_shader_parameter("col_b", col_b)
	_hole.material_override = _mat
	_hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole.extra_cull_margin = r * 2.0
	_hole.scale = Vector3.ONE * r
	add_child(_hole)
	_label = Label3D.new()
	_label.text = title
	_label.font = font if font != null else Vfx.font
	_label.font_size = 96
	_label.pixel_size = 0.02
	_label.outline_size = 18
	_label.modulate = Color(1.0, 0.93, 0.78)
	_label.outline_modulate = Color(0.1, 0.06, 0.18, 0.85)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0.0, r + 2.6, 0.0)
	_label.fixed_size = false
	add_child(_label)
	_sub = Label3D.new()
	_sub.text = sub
	_sub.font = _label.font
	_sub.font_size = 56
	_sub.pixel_size = 0.016
	_sub.outline_size = 12
	_sub.modulate = Color(0.85, 0.88, 1.0, 0.9)
	_sub.outline_modulate = Color(0.08, 0.05, 0.16, 0.8)
	_sub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sub.position = Vector3(0.0, r + 1.0, 0.0)
	add_child(_sub)


## 主城里的入口（hub_hall._ready 调）：青龙擂（东）牌坊背后那片草地的尽头，悬在离地一人多高处；
## 从擂台上看过去正好被牌坊框住。主角钻进去 → 空间跳跃接着这个黑洞冲进去 → main.enter_brawl()
const ARENA_CX := 122.0          # = hub_arena.gd 的 CX / CZ / R（不 preload：hub_hall 已经 preload 了它，这边只抄数）
const ARENA_CZ := -28.0
const ARENA_R := 40.0

static func hub_gate(hub: Node) -> Node3D:
	var g: Node3D = (load("res://scripts/brawl/brawl_gate.gd") as GDScript).new()
	g.name = "BrawlGate"
	g.set("font", hub.get("font"))
	g.set("player", hub.get("player"))
	# 从牌坊往外走，找草地的尽头（再往外就是悬空的云海）；洞摆在尽头往里 5 米、离地 7.5 米
	var x := ARENA_CX + ARENA_R + 2.0
	var gy := float(hub.call("ground", x, ARENA_CZ))
	var last_x := x
	var last_y := gy
	while x < ARENA_CX + ARENA_R + 40.0:
		var y := float(hub.call("ground", x, ARENA_CZ))
		if y < -20.0:
			break
		last_x = x
		last_y = y
		x += 1.0
	var at := Vector3(maxf(last_x - 5.0, ARENA_CX + ARENA_R + 4.0), last_y + 7.5, ARENA_CZ)
	g.set("on_enter", func() -> void: _hub_enter(hub, g))
	(hub.get("_root") as Node3D).add_child(g)
	g.global_position = at
	return g


static func _hub_enter(hub: Node, g: Node3D) -> void:
	var main: Node = hub.get("main")
	if main == null or not bool(hub.get("active")):
		return
	if bool(hub.call("_busy")) or bool(hub.get("meditating")) or bool(hub.call("duel_busy")):
		return
	var j: Node = main.call("_space_jump") if main.has_method("_space_jump") else null
	if j == null or bool(j.call("busy")):
		return
	if Profile.in_raid():
		hub.call("say", Profile.RAID_LOCK, 2.4)
		return
	j.call("open_at", g.global_position, float(g.get("r")), Color(0.55, 0.42, 1.0))
	g.call("fade", false, 0.3)
	var ok := bool(main.call("enter_brawl"))
	if not ok:
		j.call("abort")
		g.call("fade", true, 0.3)


## 回到主城（main._return_to_hall → hub.return_point(-2)）：落在黑洞前面、背对它
static func hub_return(hub: Node) -> Vector3:
	var g := (hub.get("_root") as Node3D).get_node_or_null("BrawlGate") as Node3D
	if g == null:
		return Vector3(ARENA_CX + ARENA_R + 8.0, 0.1, ARENA_CZ)
	g.call("fade", true, 0.1)
	var p := g.global_position + Vector3(-11.0, 0.0, 0.0)
	p.y = float(hub.call("ground", p.x, p.z)) + 0.1
	return p


## 跳跃接管期间：洞自己淡掉（space_jump 的黑洞在同一处接着画）
func fade(on: bool, dur := 0.35) -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _mat.set_shader_parameter("k", v), 1.0 if not on else 0.0, 0.0 if not on else 1.0, dur)
	_label.visible = on
	_sub.visible = on


func hole_pos() -> Vector3:
	return global_position


func _process(dt: float) -> void:
	_t += dt
	_cool -= dt
	var br := 1.0 + 0.035 * sin(_t * 1.7)
	_hole.scale = Vector3.ONE * r * br
	if not armed or player == null or not is_instance_valid(player) or not is_visible_in_tree() or _cool > 0.0:
		return
	if player.dead or player.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	# 竖着的一段圆柱：走到洞底下、或者飞进洞里都算（洞悬在离地一人多高的地方，走过去从下面就能钻进去）
	var pc := player.global_position + Vector3(0.0, 0.9, 0.0)
	var flat := Vector2(pc.x - global_position.x, pc.z - global_position.z).length()
	var dy := pc.y - global_position.y
	if flat < r * 0.6 and dy > -r - 2.5 and dy < r * 0.8 and on_enter.is_valid():
		_cool = 3.0
		on_enter.call()
