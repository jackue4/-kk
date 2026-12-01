extends Node3D
## 法诀 · 试诀台：法诀界面背后的那一场战斗测试。你排的诀链在这儿循环演给你看 ——
## 镜头在自己的小人右后方、斜着俯视（2026-12-01 第二轮，用户：「镜头可以稍微高一点，有点侧面俯视角看的感觉，这样的角度更舒服，
## 玩家与测试木头人的距离可以再远一点」）：小人在画面左下，六个木人在右上方摆成有前有后的一阵，法术斜着往画面深处飞；
## 放到哪个出手单元，界面上那几个诀位跟着亮（unit_fired）。
## 场景 = 启灵（抽卡）那片星界：简约繁星 + 一道银河（shaders/fj_sky，启灵那张天穹的精简版）+ 一片平静的、映着倒影的水面（shaders/fj_water）。
## 做法：就搭在主场景里很远的地方（不另开小视口）：法术走的是和局内完全同一套代码 / 特效 / 飘字，镜头换成这儿自己的那台。
##   倒影 = 一只镜像相机（小视口，和主场景共用同一个世界，不拍水面自己）拍的小图，水面着色器按水纹晃着取。
##   界面开着时整棵树是暂停的；台子和特效根（Vfx.root）临时设成「暂停也走」，关界面时还原。
## 取景（set_view）：界面挡掉画面的哪一截由页告诉这里；镜头的位置和朝向钉死不动，只用移轴（视锥上下左右挪）+ 视角把
##   「小人的脚 → 天门的高度」这一段正好放进没被挡住的那一截里、小人和木人这一摊左右居中。隐藏界面时这一截变成整屏，画面跟着放大。
##   镜头比天门还高，所以界面开着时画面里看不到天，星和银河是映在水面上的；隐藏界面后顶上才露出一线地平线。
## 目标只有台上的木人（ctx.targets），灵力不扣，伤害照算（看飘字）。故意不写 class_name。

signal unit_fired(idx: int, slots: Array)
signal cycle_done(dmg_units: float, secs: float)

const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjCtx := preload("res://scripts/fajue/fj_ctx.gd")
const FjCast := preload("res://scripts/fajue/fj_cast.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjWheel := preload("res://scripts/fajue/fj_wheel.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const VoxelHero := preload("res://scripts/voxel_hero.gd")
const Rig := preload("res://scripts/fighter_rig.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const SKY := preload("res://shaders/fj_sky.gdshader")
const WATER := preload("res://shaders/fj_water.gdshader")
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const STAR_PATH := "res://assets/inherit/draw3d/stars.png"

## 搭在哪：离主城够远、够低，主城的东西不会进画面
const ORIGIN := Vector3(5200.0, -2400.0, 5200.0)
## 坐标：水面 y = 0，小人朝 −z 出手。镜头在小人的右后方（+x、+z）高处，往左前方斜着俯视（偏航约 32°、俯角约 24°）。木人：
##   0 正面的主目标（法术瞄它，离小人十三米）、1 它身后（穿云续飞打得到）、2 / 3 左右两翼（一化三分打、迸裂 / 驻阵圈得到）、
##   4 / 5 左后 / 右后远处（圈不到：看得出范围到哪）
const DOLL_AT := Vector3(-1.5, 0.0, 5.0)
const DUMMY_AT := [Vector3(0.5, 0.0, -8.0), Vector3(0.45, 0.0, -12.6), Vector3(-3.1, 0.0, -7.2), Vector3(4.1, 0.0, -9.2),
		Vector3(-6.7, 0.0, -13.0), Vector3(7.3, 0.0, -13.8)]
const EYE := Vector3(10.2, 10.4, 15.5)
const LOOK := Vector3(-0.5, 1.5, -1.5)
const WATER_Y := -0.05            # 水面比「地面」低一点：贴地的法阵 / 白霜不和水面抢深度
const TOP_H := 7.9                # 界面开着时画面顶上留到多高（天降的天门在 6.5 米；化巨的天门大一圈，别被顶栏那条数值压住）
const TOP_H_FULL := 10.6          # 隐藏界面时（连叠两条天降的 9.5 米天门也在画面里）
const NIGHT := 0.72               # 天色（0 薄暮 / 1 夜）：比启灵待机时暗一截，法术的颜色才跳得出来
const HOR := Color(0.72, 0.73, 0.9)
const HOR_NIGHT := Color(0.13, 0.14, 0.3)

var player: Player
var cam: Camera3D
var ctx: RefCounted
var wheel: Node3D

var _doll: Node3D
var _hero: VoxelHero
var _rig: Rig
var _dummies: Array = []
var _prev_cam: Camera3D
var _restore: Array = []      # [节点, 原来的 process_mode]
var _trauma := 0.0
var _t := 0.0
var _units: Array = []
var _recharge := 0.55
var _ptr := 0
var _wait := 0.8
var _cyc_dmg := 0.0
var _cyc_t := 0.0
var _cyc_secs := -1.0         # ≥ 0 = 上一轮放完了、伤害还没报（等最后几道飞到、下一轮出手前再报）
var _gest := 0.0
var _aim := Vector3.FORWARD
var _paused_loop := false
var _cam_base := Transform3D()
var rules: RefCounted
var _xinfa: Array = []
var _echo: Array = []
var _echo_t := 0.0
var fast := false             # 悟得神通时：马上演这一道（不等上一轮收尾）
# 场景
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _refl: SubViewport
var _rcam: Camera3D
var _rips: Array = []         # 涟漪 [x, z, t0, amp]（台子坐标；最多 8 个，循环用）
var _rip_i := 0
var _rip_last := {}           # 目标实例号 → 上一圈涟漪的时刻（连着挨打别一帧一圈）
var _ring_pulse := 0.0
# 取景：x = 没被界面挡住的那一截的上沿（占屏高的几成，从上往下数），y = 下沿（小人的脚落在这儿），z = 上沿对着多高的地方
var _view := Vector3(0.06, 0.55, TOP_H)
var _view_to := Vector3(0.06, 0.55, TOP_H)
# 左右：没被两列挡住的是屏宽的哪一段（x = 左沿、y = 右沿，占屏宽的几成）；小人和木人这一摊在这一段里居中
var _vx := Vector2(0.14, 0.83)
var _vx_to := Vector2(0.14, 0.83)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	global_position = ORIGIN
	_build_world()
	_build_doll()
	_build_dummies()
	ctx = FjCtx.for_stage(self, player, _doll)
	rules = FjRules.new()
	ctx.set("rules", rules)
	wheel = FjWheel.new()
	wheel.set("who", _doll)
	wheel.set("center_fn", Callable(self, "doll_center"))
	wheel.set("aim_fn", Callable(self, "_aim_now"))
	wheel.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(wheel)
	# 特效根和飘字层：暂停时也照走
	for n: Variant in [Vfx.root, DmgPop.inst]:
		if n is Node and is_instance_valid(n):
			_restore.append([n, (n as Node).process_mode])
			(n as Node).process_mode = Node.PROCESS_MODE_ALWAYS
	_prev_cam = get_viewport().get_camera_3d()
	cam.make_current()
	_fit()
	_fit_refl()
	_sync_mirror()


func _exit_tree() -> void:
	for r: Array in _restore:
		if is_instance_valid(r[0]):
			(r[0] as Node).process_mode = r[1]
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()


static func _v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


## 天上一个方向：方位角（0 = 正前 −z，正 = 往右）、仰角（度）
static func _sky_dir(az: float, el: float) -> Vector3:
	var a := deg_to_rad(az)
	var e := deg_to_rad(el)
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))


func _build_world() -> void:
	var noise := load(NOISE_PATH) as Texture2D
	var hor := _v3(HOR.lerp(HOR_NIGHT, NIGHT))
	# 镜头：位置 / 朝向钉死，取景靠移轴（_fit）。环境自带（不吃主场景的天 / 雾 / 辉光）
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 1.0)
	env.ambient_light_energy = 0.9
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam = Camera3D.new()
	cam.near = 0.3
	cam.far = 1600.0
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.environment = env
	add_child(cam)
	_cam_base = Transform3D(Basis.looking_at(LOOK - EYE, Vector3.UP), EYE)
	cam.transform = _cam_base
	# 天穹：启灵星界那片天的精简版（跟着镜头走的大球，从里面看）：星、银河、右边一抹星云、地平线一线雾
	var sm := SphereMesh.new()
	sm.radius = 900.0
	sm.height = 1800.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky = MeshInstance3D.new()
	_sky.mesh = sm
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 4000.0
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY
	_sky_mat.set_shader_parameter("star_tex", load(STAR_PATH))
	_sky_mat.set_shader_parameter("noise_tex", noise)
	# 银河：横在镜头正对的那片天上，从左边低处斜着升到右上（方位都相对镜头的朝向；仰角是着色器「往上提」过以后的）。
	# 界面开着时它不直接进画面，是映在远处那一截水面上
	var az0 := -rad_to_deg(atan2(EYE.x - LOOK.x, EYE.z - LOOK.z))
	var ma := _sky_dir(az0 - 46.0, 11.0)
	var mn := ma.cross(_sky_dir(az0 + 40.0, 30.0)).normalized()
	_sky_mat.set_shader_parameter("mw_n", mn)
	_sky_mat.set_shader_parameter("mw_a", ma)
	_sky_mat.set_shader_parameter("mw_b", mn.cross(ma).normalized())
	_sky_mat.set_shader_parameter("mw_k", 0.9)
	_sky_mat.set_shader_parameter("neb_dir", _sky_dir(az0 + 30.0, 40.0))
	_sky_mat.set_shader_parameter("neb_k", 0.55)
	_sky_mat.set_shader_parameter("night", NIGHT)
	_sky_mat.set_shader_parameter("hor_col", hor)
	_sky.material_override = _sky_mat
	add_child(_sky)
	_sky.position = EYE
	# 镜像相机拍倒影（和主场景同一个世界；不拍水面自己 —— 水面在第 2 层）
	_refl = SubViewport.new()
	_refl.own_world_3d = false
	_refl.transparent_bg = false
	_refl.msaa_3d = Viewport.MSAA_DISABLED
	_refl.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_refl.gui_disable_input = true
	_refl.size = Vector2i(160, 90)
	add_child(_refl)
	_rcam = Camera3D.new()
	_rcam.near = cam.near
	_rcam.far = cam.far
	_rcam.projection = Camera3D.PROJECTION_FRUSTUM
	_rcam.cull_mask = 0xFFFFF & ~2
	_rcam.environment = env
	_refl.add_child(_rcam)
	_rcam.current = true
	# 水面
	for i in 8:
		_rips.append(Vector4(0.0, 0.0, -100.0, 0.0))
	var pm := PlaneMesh.new()
	pm.size = Vector2(2600.0, 2600.0)
	var water := MeshInstance3D.new()
	water.mesh = pm
	water.layers = 2
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.extra_cull_margin = 100.0
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = WATER
	_water_mat.set_shader_parameter("refl_tex", _refl.get_texture())
	_water_mat.set_shader_parameter("noise_tex", noise)
	_water_mat.set_shader_parameter("ring_tex", UiStyle.tex("meta_ring"))
	_water_mat.set_shader_parameter("hor_col", hor)
	_water_mat.set_shader_parameter("ring_at", Vector2(DOLL_AT.x, DOLL_AT.z))
	_water_mat.set_shader_parameter("ring_r", 1.9)
	_water_mat.set_shader_parameter("rip_n", 4 if Vfx.lite else 8)
	_water_mat.set_shader_parameter("fog_k", 0.0036)
	_water_mat.set_shader_parameter("grid_far", 0.019)
	water.material_override = _water_mat
	add_child(water)
	water.position = Vector3(0.0, WATER_Y, 0.0)
	# 一盏从镜头这边打过去的灯（主场景的太阳照到这儿角度不定）
	var key := DirectionalLight3D.new()
	key.light_energy = 0.9
	key.light_color = Color(1.0, 0.96, 0.92)
	key.shadow_enabled = false
	add_child(key)
	key.global_basis = Basis.looking_at(Vector3(-0.42, -0.75, -0.52).normalized(), Vector3.UP)


# ------------------------------------------------------------------ 取景

## 页告诉这里：没被界面挡住的是屏高的哪一截（top / bot = 占屏高的几成，从上往下数）、屏宽的哪一段（left / right，两列之间）；
## full = 界面收起来了（画面顶上留得更高）。snap = 不缓动，直接到位（开页那一下 / 窗口变了）
func set_view(top: float, bot: float, full := false, snap := false, left := 0.0, right := 1.0) -> void:
	_view_to = Vector3(clampf(top, 0.0, 0.4), clampf(bot, 0.3, 0.95), TOP_H_FULL if full else TOP_H)
	_vx_to = Vector2(clampf(left, 0.0, 0.4), clampf(right, 0.6, 1.0))
	if snap:
		_view = _view_to
		_vx = _vx_to
	if cam != null:
		_fit()


## 把「小人的脚 → 主目标头顶 _view.z 米高」这一段正好放进屏高的 [_view.x, _view.y] 里，小人和木人这一摊左右居中：
## 镜头不转、不挪，只改视锥（视角 + 上下左右移轴）。画面太窄时（竖着的窗口）放宽一点视角，别把两头的切到画外
func _fit() -> void:
	var inv := _cam_base.basis.inverse()
	var a: Vector3 = inv * (Vector3(DOLL_AT.x, 0.0, DOLL_AT.z) - EYE)
	var t0: Vector3 = DUMMY_AT[0]
	var b: Vector3 = inv * (Vector3(t0.x, _view.z, t0.z + 1.2) - EYE)
	var ty_a := a.y / maxf(-a.z, 0.01)
	var ty_b := b.y / maxf(-b.z, 0.01)
	var f := (_view.y - _view.x) / maxf(ty_b - ty_a, 0.01)
	# 左右：小人 + 各个木人落在镜头里的哪一段
	var lo := a.x / maxf(-a.z, 0.01)
	var hi := lo
	for d: Vector3 in DUMMY_AT:
		var c: Vector3 = inv * (d - EYE)
		var tx := c.x / maxf(-c.z, 0.01)
		lo = minf(lo, tx)
		hi = maxf(hi, tx)
	var vs := Vector2(1600.0, 900.0)
	if is_inside_tree():
		vs = get_viewport().get_visible_rect().size
	var asp := vs.x / maxf(vs.y, 1.0)
	# 两头各留一点身位，整摊放进 [_vx.x, _vx.y] 这一段屏宽里、居中
	f = minf(f, maxf((_vx.y - _vx.x) * 0.5 - 0.02, 0.1) * asp / ((hi - lo) * 0.5 + 0.03))
	var sx := (lo + hi) * 0.5 - ((_vx.x + _vx.y) * 0.5 - 0.5) * asp / f
	var sy := ty_a + (_view.y - 0.5) / f
	cam.size = cam.near / f
	cam.frustum_offset = Vector2(sx, sy) * cam.near
	cam.fov = rad_to_deg(2.0 * atan(0.5 / f))      # 移轴投影不看这个数；Vfx.px_size 之类按视角折像素的地方会读它
	if _rcam != null:
		# 镜像相机的上方向是反的：上下移轴取反，左右不变
		_rcam.size = cam.size
		_rcam.frustum_offset = Vector2(sx, -sy) * cam.near
		_rcam.fov = cam.fov


## 镜像相机：位置、三根轴都对水面镜像，再把上方向反过来（保持右手系；图是上下颠倒的，水面着色器里翻回来）
func _sync_mirror() -> void:
	if _rcam == null or not _rcam.is_inside_tree():
		return
	var xf := cam.global_transform
	var wy := global_position.y + WATER_Y
	var bx := xf.basis.x
	var by := xf.basis.y
	var bz := xf.basis.z
	var p := xf.origin
	_rcam.global_transform = Transform3D(Basis(Vector3(bx.x, -bx.y, bx.z), -Vector3(by.x, -by.y, by.z), Vector3(bz.x, -bz.y, bz.z)),
			Vector3(p.x, 2.0 * wy - p.y, p.z))
	_sky.global_position = p


## 倒影的小图跟着窗口大小走（小一半；手机档再小一点、最多按 720 线算）
func _fit_refl() -> void:
	if _refl == null or not is_inside_tree():
		return
	var px := Vector2(get_viewport().get_visible_rect().size)
	var win := get_window()
	if win != null:
		px = Vector2(win.size)
	var cap := 720.0 if Vfx.lite else 1440.0
	if px.y > cap:
		px *= cap / px.y
	var rk := 0.42 if Vfx.lite else 0.5
	var want := Vector2i(maxi(int(roundf(px.x * rk)), 32), maxi(int(roundf(px.y * rk)), 18))
	if _refl.size != want:
		_refl.size = want


## 自检用：小人的脚、各个木人的脚、主目标头顶的天门（6.5 米 / 连叠两条天降的 9.5 米）在世界里的位置
func probe() -> Dictionary:
	var o := global_position
	var ds: Array = []
	for d: Vector3 in DUMMY_AT:
		ds.append(o + d)
	var t0: Vector3 = DUMMY_AT[0]
	return {"doll": o + DOLL_AT, "dummies": ds, "gate": o + t0 + Vector3(0.0, 6.5, 1.04), "gate2": o + t0 + Vector3(0.0, 9.5, 1.52)}


## 水面上一圈涟漪（台子坐标的 xz）
func ripple(at: Vector2, amp := 1.0) -> void:
	if _water_mat == null:
		return
	_rips[_rip_i] = Vector4(at.x, at.y, _t, amp)
	_rip_i = (_rip_i + 1) % (4 if Vfx.lite else 8)
	var arr := PackedVector4Array()
	for v: Vector4 in _rips:
		arr.append(v)
	_water_mat.set_shader_parameter("rip", arr)


func _build_doll() -> void:
	_doll = Node3D.new()
	_doll.position = DOLL_AT
	add_child(_doll)
	var hid := Profile.hero()
	var def := HeroDefs.def_of(hid)
	if def.is_empty():
		def = HeroDefs.def_of(HeroDefs.DEFAULT)
	var turn := Node3D.new()
	_doll.add_child(turn)
	# 背对镜头、朝着主目标（模型本来就朝 −z，只偏过去一点）
	var to: Vector3 = (DUMMY_AT[0] as Vector3) - DOLL_AT
	turn.rotation.y = atan2(-to.x, -to.z)
	_aim = Vector3(to.x, 0.0, to.z).normalized()
	_hero = VoxelHero.new({}, true, false, Profile.realm(), HeroSkin.hero_key(str(def.get("skin", ""))))
	turn.add_child(_hero)
	_rig = Rig.new(_hero, Node3D.new(), 1.0, -0.375, 0.72)
	var pmap: Variant = def.get("pose_map", {})
	if pmap is Dictionary:
		_rig.remap = pmap
	var idle := str(_rig.remap.get("f_idle", "f_idle"))
	if Poses.has_def(idle):
		_rig.snap(Poses.get_pose(idle))
	_set_always(_doll)


func _set_always(n: Node) -> void:
	n.process_mode = Node.PROCESS_MODE_ALWAYS


func _build_dummies() -> void:
	for i in DUMMY_AT.size():
		var d := EnemyDummy.new()
		d.kind = 0
		d.max_hp = 1.0e9
		d.hp = d.max_hp
		d.process_mode = Node.PROCESS_MODE_ALWAYS
		d.position = DUMMY_AT[i]
		add_child(d)
		# 面朝小人
		var to: Vector3 = DOLL_AT - (DUMMY_AT[i] as Vector3)
		d.rotation.y = atan2(to.x, to.z)
		_dummies.append(d)


# ------------------------------------------------------------------ ctx 用的接口

func targets() -> Array:
	var out: Array = []
	for d: EnemyDummy in _dummies:
		if is_instance_valid(d) and d.alive:
			out.append(d)
	return out


func floor_y(_p: Vector3) -> float:
	return ORIGIN.y


func add_trauma(v: float) -> void:
	_trauma = minf(_trauma + v, 1.0)


func on_hit(e: Node3D, info: Dictionary, res: int) -> void:
	if res != 0:
		return
	var base := maxf(player.hero_base(), 1.0) if player != null and is_instance_valid(player) else 1.0
	var units := float(info.get("dmg", 0.0)) / base
	if player != null and is_instance_valid(player):
		_cyc_dmg += units
	# 挨打的木人脚下荡开一圈水纹（同一个木人隔一小会儿才再荡，万剑齐发时别一帧一圈）
	if is_instance_valid(e):
		var id := e.get_instance_id()
		if _t - float(_rip_last.get(id, -10.0)) > 0.22:
			_rip_last[id] = _t
			var lp := e.global_position - global_position
			ripple(Vector2(lp.x, lp.z), clampf(0.3 + 0.3 * units, 0.3, 1.1))


## 持续伤害（毒 / 灼）也算进实测（fj_elem.gd 每跳报一次，单位 = 招式单位）
func on_dot(units: float) -> void:
	_cyc_dmg += units


func doll_center() -> Vector3:
	return _doll.global_position + Vector3(0.0, 0.95, 0.0)


func _aim_now() -> Vector3:
	return _aim


# ------------------------------------------------------------------ 循环预演

## 换一条诀链：从头演
func set_chain(chain: Array, xinfa: Array = []) -> void:
	_xinfa = xinfa
	rules.call("set_xinfa", xinfa)
	if player != null and is_instance_valid(player):
		rules.set("mp_cap", player.mp_max())
		rules.set("mp_k", player.mp_max() / 90.0)      # 灵力消耗跟着灵力池放大（fj_rules.mp_k）
	var comp: Dictionary = rules.call("compile", chain)
	_units = comp["units"]
	_echo = []
	_recharge = float(comp["recharge"])
	_ptr = 0
	_wait = 0.55
	_cyc_dmg = 0.0
	_cyc_t = 0.0
	_cyc_secs = -1.0
	if is_instance_valid(wheel):
		wheel.call("set_state", _units.size(), _units.size(), _next_spell())
		wheel.set("show_to", 1.0 if not _units.is_empty() else 0.35)


func _next_spell() -> String:
	if _units.is_empty():
		return ""
	return str(((_units[_ptr % _units.size()] as Dictionary)["spells"] as Array)[0])


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_tick_doll(dt)
	_tick_cam(dt)
	_tick_scene(dt)
	if is_instance_valid(wheel) and rules != null:
		wheel.call("set_mult", float(rules.call("mult_now")))
	for d: EnemyDummy in _dummies:
		if is_instance_valid(d):
			d.hp = d.max_hp
	# 飘字层是头一次飘字时才建的：建出来了就让它暂停时也走
	var pop: Variant = DmgPop.inst
	if pop is Node and is_instance_valid(pop) and (pop as Node).process_mode != Node.PROCESS_MODE_ALWAYS:
		_restore.append([pop, (pop as Node).process_mode])
		(pop as Node).process_mode = Node.PROCESS_MODE_ALWAYS
	if _units.is_empty() or _paused_loop:
		return
	rules.call("tick", dt)
	if not _echo.is_empty():
		_echo_t -= dt
		if _echo_t <= 0.0:
			var es := _echo
			_echo = []
			_fire(es)
	_cyc_t += dt
	_wait -= dt
	if _wait > 0.0:
		return
	if _cyc_secs >= 0.0:
		# 上一轮的实测：歇的这一会儿里最后几道也落地了，现在才报（放完就报的话，还在路上的那几道会漏掉、记到下一轮头上）
		cycle_done.emit(_cyc_dmg, _cyc_secs)
		_cyc_dmg = 0.0
		_cyc_secs = -1.0
	var u: Dictionary = _units[_ptr]
	var plan: Dictionary = rules.call("cast", _ptr, 1.0)
	_fire(plan["specs"] as Array)
	if bool(plan["echo"]):
		_echo = rules.call("echo_specs", plan["specs"])
		_echo_t = 0.2
	unit_fired.emit(_ptr, u["slots"])
	_ptr += 1
	_wait = maxf(float(u["delay"]) * float(plan["delay_k"]), 0.16)
	if _ptr >= _units.size():
		_ptr = 0
		rules.call("cycle_end")
		# 一轮放完：回气，再多等一会儿让最后一道飞完、看清结果
		var rest := maxf(_recharge, 0.5) + 1.1
		_wait += rest
		if is_instance_valid(wheel):
			wheel.call("recharge", _wait)
		_cyc_secs = _cyc_t
		_cyc_t = -rest
	if is_instance_valid(wheel):
		wheel.call("set_state", _units.size(), _units.size() - _ptr, _next_spell())


func _fire(groups: Array) -> void:
	var target: Node3D = _dummies[0]
	var from: Vector3 = wheel.call("muzzle")
	var aim := (Proj.aim_of(target) - from).normalized()
	_aim = aim
	var heavy := 0.0
	for gi in groups.size():
		var spec: Dictionary = groups[gi]
		var origin := from
		var side := 1.0
		if gi % 2 == 1:
			origin = wheel.call("other_side")
			side = -1.0
			FjFx.rune_flash(origin, -aim, 0.42, str(spec["spell"]), 0.12, {"fill": 0.5})
		elif gi >= 2:
			origin = from + Vector3(0.0, 0.5 * float(gi >> 1), 0.0)
		FjCast.fire(ctx, spec, origin, (Proj.aim_of(target) - origin).normalized(), target, {"side": side})
		heavy = maxf(heavy, float(int(spec["giant"])))
	wheel.call("kick", aim, 1.0 + heavy)
	_gest = 0.3
	_ring_pulse = 1.0
	if _rig != null and Poses.has_seq("f_point"):
		_rig.play("f_point")


func _tick_doll(dt: float) -> void:
	if _hero == null:
		return
	_gest = maxf(_gest - dt, 0.0)
	var on := _gest > 0.0
	_hero.animate(dt, 0.0, 0.0, false, on)
	_rig.w_up_target = 1.0 if on else 0.0
	_rig.w_leg_target = 0.0
	_rig.update(dt)
	_rig.apply(dt)


func _tick_cam(dt: float) -> void:
	# 取景往页要的那一截缓过去（只在显隐界面 / 窗口变了的时候动；平时一动不动）
	if not _view.is_equal_approx(_view_to) or not _vx.is_equal_approx(_vx_to):
		var k := 1.0 - exp(-9.0 * dt)
		_view = _view.lerp(_view_to, k)
		_vx = _vx.lerp(_vx_to, k)
		if _view.distance_to(_view_to) < 0.0015 and _vx.distance_to(_vx_to) < 0.0015:
			_view = _view_to
			_vx = _vx_to
		_fit()
	_trauma = maxf(_trauma - dt * 1.8, 0.0)
	var s := _trauma * _trauma
	var off := Vector3(sin(_t * 61.0), sin(_t * 47.0 + 1.3), 0.0) * 0.16 * s
	# 机位平时钉死不动（用户不要界面里的镜头自己晃）；只有重手砸下来那一下震一震
	cam.transform = Transform3D(_cam_base.basis, _cam_base.origin + _cam_base.basis * off)
	_sync_mirror()


func _tick_scene(dt: float) -> void:
	_ring_pulse = maxf(_ring_pulse - dt * 2.6, 0.0)
	_sky_mat.set_shader_parameter("t", _t)
	_water_mat.set_shader_parameter("t", _t)
	_water_mat.set_shader_parameter("ring_rot", _t * 0.1)
	_water_mat.set_shader_parameter("ring_k", 0.34 * (1.0 + 0.12 * sin(_t * 1.7)) + 0.3 * _ring_pulse * _ring_pulse)
	_fit_refl()
