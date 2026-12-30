extends Node3D
## 搜打撤的小怪 / 区域 Boss（数据见 raid_data.gd 的 MOBS）。
## 造型：资源库里的带骨骼模型（creature_model.gd，按 raid_data.gd 里的 model / elite_model 取），
##   待机 / 走 / 跑 / 攻击 / 受击 / 死亡都用模型自带的动画；离主角太远的停掉动画省开销。
##   精英：换一套模型（没有专门模型的放大一圈）+ 轮廓泛光 + 脚下法阵；Boss：巨大体型 + 泛光 + 大法阵。
##   模型缺失时退回几块方块拼的老造型（四足兽 / 浮空 / 人形巨汉）。
## 行为：闲逛 → 发现主角追上去 → 蓄势（身上一闪）→ 扑击 / 吐弹 → 喘息。Boss 另有震地（脚下一圈预警后炸开）。
## 伤害出入口和现有三套战斗都接上：
##   · 地面近战（PlayerMelee 找 "swordsmen" 组）：receive_hit / is_hostile / is_airborne / chip_colors …
##   · 飞剑 / 法术（spell_projectile.gd 找 "air_foes" 组）：receive_hit
##   · 空战拳脚（air_melee.gd）：air_hit，重击可以把小怪打飞、砸地
##   打主角：主角在地面走 PlayerMelee.receive_attack（能弹反 / 格挡 / 闪避），在空战走 AirMelee.receive_attack。
## 故意不写 class_name：用 preload 引用。

signal died(mob: Node3D)

const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Data := preload("res://scripts/raid_data.gd")
const Gear := preload("res://scripts/gear/gear.gd")      # 2026-12-10 装备：暴击飘字（Gear.crit_flag）、铁拳重击（Gear.hit_heavy）
const Models := preload("res://scripts/creature_model.gd")
const OVERLAY := preload("res://shaders/creature_overlay.gdshader")
const BOSS_OVERLAY := preload("res://shaders/boss_kit/bk_overlay.gdshader")
const BkHit := preload("res://scripts/boss_kit/bk_hit.gd")
const RING := preload("res://shaders/mob_ring.gdshader")
const GlitchDeath := preload("res://scripts/glitch_death.gd")      # 2026-12-15 死亡：彩色闪烁 + 电子分解消融（_leave_corpse）
const DmgPop := preload("res://scripts/dmg_pop.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")      # 只借 off_view：在不在画面外
const Turns := preload("res://scripts/raid_kit/rk_turns.gd")      # 2026-12-16 轮流出手：同时追 / 同时出手的名额
## 2026-11-30 受击反馈（用户：「攻击野怪时增加一些明显的受击反馈，比如颜色，特效」）：
##   颜色 = 叠加层先白后红（creature_overlay 的 flash / hit_col，FLASH_DECAY 秒数约 0.25）；首领不闪白，打中哪儿哪儿裂（bk_overlay + bk_hit，2026-12-16）；
##   形变 = 身子被打得一扁、往受力方向一晃再弹回（_punch，走战斗时间：顿帧那几帧正好停在最扁的时候）；
##   特效 = 打中处迸几块这只怪颜色的碎块 + 一圈细环（攻击方自己的命中特效之外，技能 / 法术打中也有）。
const FLASH_DECAY := 4.0
const HIT_COL := Color(1.0, 0.22, 0.10)

enum S { IDLE, CHASE, WIND, STRIKE, RECOVER, STUN, BLOWN, SLAM, DEAD }

const AGGRO := 26.0
const LEASH := 70.0
const G := 22.0
## 模型按体型缩放到的 [身高, 身长 / 身宽] 上限（size = 1 时，米）
const FIT := {"beast": [1.7, 2.8], "floater": [1.25, 1.7], "brute": [2.5, 2.7]}
const ANIM_RANGE := 90.0       # 离主角超过这么远就不播动画
const SIZE_CAP := 1.1          # 普通怪的体型上限（数据表里最大的写着 1.35）
const ELITE_SIZE := 1.1        # 精英比普通的大多少
const BOSS_SIZE := 0.6         # 首领的体型 = 数据表里的 size × 这个
const PERSONAL := 0.55         # 主角的中心离怪的身体表面不到这么近就互相顶开（_keep_apart）
const KEEP_SURF := 1.25        # 近战的怪追到身体表面离对方这么远就不再往前拱

var player: Player
var def: Dictionary = {}
var region := 0
var hp_max := 100.0
var hp := 100.0
var atk := 6.0
var display_name := "妖兽"
var boss := false
var floor_fn := Callable()     # func(x, z) -> 地面高度
var home := Vector3.ZERO
var anchor := Vector3.INF      # 刷怪点的怪（raid_camps.gd）：点的中心。追丢了回这里，alert 也不改它
var state := S.IDLE
## 数值（raid_manager.gd 的 _spawn_mob 生成时填）：lv 等级；elite 精英（生命 ×2.5、伤害 ×1.5，身上泛光、个头大一圈）。
## 2026-11-23 数值重构：hp_max / atk 是大世界的实数（区域境界档的量级，CS.mob_scale）；防御不存在这里（字段名 def 是物种表），
## 出手时按（region, lv）现算——别人名下的木偶有同样的 region / lv，两边算出来一样
var lv := 1
var elite := false
var xp_k := 1.0
var roaming := false           # 游荡 Boss（不守巢穴）
var dmg_in := Callable()       # func(主角打出的伤害) -> 实际扣的血（raid_manager.player_dmg_vs.bind(自己)：按主角等级和这只怪的防御换算）
var atk_out := Callable()      # func(怪的伤害) -> 打在主角 100 点血条上的值（raid_manager.to_player_from.bind(自己)）
## 被别的修士（AI）引走：追着它打，打中调它的 mob_hit；主角一动手就转回来打主角
## 联机：puppet = 别人名下的怪在自己这边的木偶（不跑 AI，按主人发来的位置 / 血量走；挨打把伤害发回给主人）
var puppet := false
var net_owner := 0
var net_id := 0
var net_hit := Callable()      # func(木偶, info)：打在木偶上
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_stale := 0.0
var decoy: Node3D = null
var slain_by_rival := false
## ---- 2026-11-24 搜打撤新图（scripts/ex/）的可选挂点：默认全关，不设就和原来一模一样（老大世界的怪不受影响）----
## 挡墙：func(from: Vector3, to: Vector3) -> bool（脚底位置，true = 这一步走不过去）。设了就按「整步 → 只走 X → 只走 Z → 停」贴墙滑
var block_fn := Callable()
## 技能大脑（ex_boss.gd）：设了就每帧先调 brain.mob_tick(self, cdt) -> int：
##   0 = 照常跑下面的状态机；1 = 大脑接管行为（不跑状态机，但照常按 _vel 移动 / 挡墙 / 贴地 / 转身 / 放动画）；
##   2 = 大脑连位置都自己摆（只剩闪光 / 动画 / 血条）。大脑有这些方法才调：accept_hit(主角位置) -> bool（主角这一下算不算）、
##   filter_damage(伤害) -> float（扣血前最后改一次，<= 0 不扣）、dealt(打在对方条上的点数)（它打中人以后，嗜血回血用）
var brain: Object = null
## 造型覆盖：model_key 非空就用它代替 def 里的 model / elite_model（"-" = 什么都不建，身体由外部挂，比如 ex_worm.gd）；
## size_k 体型再乘一下；tag_text 非空就当名牌文字（不带 Lv.）
var model_key := ""
var size_k := 1.0
var tag_text := ""

var _body: Node3D
var _mats: Array[StandardMaterial3D] = []
var _t := 0.0
var _dur := 0.0
var _vel := Vector3.ZERO
var _facing := 0.0
var _cd := 1.0
var _wander := Vector3.ZERO
var _wander_t := 0.0
var _hit_done := false
var _rules: Array = []         # rk_turns.gd 按等级的那一档（首领不用）
var _tkey := 0                 # 报到在谁的名单里（被追的人的 instance id）
var _turn := false             # 轮到我出手
var _turn_ms := 0
var _side := 1.0               # 没轮到时往哪边绕
var _side_t := 0.0
var _flash := 0.0
var _size := 1.0
var _float := false
var _ranged := false
var _spd := 7.0
var _bolts: Array = []
var _tag: Label3D
var _slam_cd := 6.0
var _slam_pos := Vector3.ZERO
var _phase := 0.0
var _legs: Array[Node3D] = []
var _model := {}               # creature_model.place() 的返回（空 = 用方块造型）
var _anim: AnimationPlayer
var _clips := {}
var _overlay: ShaderMaterial
var _hit: BkHit = null         # 首领才有：打中哪儿哪儿裂，不整身闪白（2026-12-16）
var _overlay_on := false
var _edge := 0.0                # 叠加层上现在的轮廓光强度
var _edge_col := Color(0, 0, 0)
var _anim_state := -1
var _anim_role := ""
var _anim_dirty := true
var _top := 1.7                # 头顶高度（血条 / 名牌挂在上面）
## 身体在水平面上的半宽（本地 X）/ 半长（本地 Z）和它的中心相对脚底原点的偏移（米，已乘体型）：见 _fit_body / body_reach。
## 2026-11-23：近战贴身、瞬移落点、怪自己追击 / 扑击停在哪儿都按这个「身体表面」算（以前按中心 + 一个小半径，首领身长近六米，人会站进模型里）
var _half_x := 0.5
var _half_z := 0.5
var _body_off := Vector2.ZERO
var _mid := 0.95               # 身体中心高度
var _ring: MeshInstance3D
var _punch := 0.0              # 受击形变（1 → 0）
var _punch_dir := Vector3.ZERO # 受力方向（世界）
var _last_src := ""            # 最后一下是谁打的（"me" 主角 / "ally" 别人）：击杀印、击杀顿帧只给主角


func _ready() -> void:
	add_to_group("swordsmen")
	add_to_group("air_foes")
	home = global_position
	display_name = ("精英·" + str(def.get("elite_name", def["name"]))) if elite else str(def["name"])
	boss = def.get("boss", false)
	# 体型（2026-11-20 整体收小，用户反馈大世界里的怪太大）：普通怪最多 SIZE_CAP 倍，精英只大一成（原来大四分之一），
	# 首领是数据表里的六成（原来最高的站着七米半，现在四米半）。攻击距离、血条、法阵都跟着 _size 走，不用另改
	_size = float(def["size"])
	_size = _size * BOSS_SIZE if boss else minf(_size, SIZE_CAP) * (ELITE_SIZE if elite else 1.0)
	_size *= size_k
	_float = def["shape"] == "floater" or bool(def.get("fly", false))
	_ranged = def["ranged"]
	_spd = def["spd"]
	hp = hp_max
	_cd = randf_range(0.5, 1.5)
	_phase = randf() * TAU
	_build()


func _exit_tree() -> void:
	for b: Array in _bolts:
		if is_instance_valid(b[0]):
			(b[0] as Node).queue_free()
	_bolts.clear()


# ---------- 造型 ----------
## 每种怪的方块合并成三个网格（身体一个、两组肢体各一个），同种怪共用；一只怪只有三次绘制调用，不投影。

static var _mesh_cache := {}
## 区域给的轮廓光（raid_manager.gd 按主角所在的区域渐变着设进来）：暗的区域里所有怪都勾一圈，亮的区域是 0
static var look_rim := 0.0
static var look_rim_col := Color(1.0, 1.0, 1.0)
const EDGE_RANGE := 70.0        # 离主角这么远以内才勾（再远就几个像素，不值得多画一遍）


static func _at(pos: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pos)


## 返回 [身体网格, 肢体 A 网格, 肢体 B 网格, 肢体轴心 A, 肢体轴心 B]
static func _meshes(d: Dictionary) -> Array:
	var key: String = d["name"]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var cols: Array = d["cols"]
	var a: Color = cols[0]
	var b: Color = cols[1]
	var e: Color = cols[2]
	e = Color(e.r * 1.8, e.g * 1.8, e.b * 1.8)
	var body := SurfaceTool.new()
	var la := SurfaceTool.new()
	var lb := SurfaceTool.new()
	for st: SurfaceTool in [body, la, lb]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pa := Vector3(0, 0.6, 0)
	var pb := Vector3(0, 0.6, 0)
	match str(d["shape"]):
		"beast":
			Data.add_box(body, Vector3(0.7, 0.6, 1.5), _at(Vector3(0, 0.85, 0)), a)
			Data.add_box(body, Vector3(0.6, 0.55, 0.6), _at(Vector3(0, 1.1, -0.95)), a)
			Data.add_box(body, Vector3(0.4, 0.3, 0.4), _at(Vector3(0, 0.98, -1.35)), b)
			Data.add_box(body, Vector3(0.16, 0.3, 0.12), _at(Vector3(-0.2, 1.5, -0.85)), b)
			Data.add_box(body, Vector3(0.16, 0.3, 0.12), _at(Vector3(0.2, 1.5, -0.85)), b)
			Data.add_box(body, Vector3(0.12, 0.1, 0.06), _at(Vector3(-0.17, 1.2, -1.26)), e)
			Data.add_box(body, Vector3(0.12, 0.1, 0.06), _at(Vector3(0.17, 1.2, -1.26)), e)
			Data.add_box(body, Vector3(0.18, 0.18, 0.8), _at(Vector3(0, 1.0, 1.05)), b)
			# 对角的两条腿一组：一组前摆时另一组后摆
			Data.add_box(la, Vector3(0.2, 0.6, 0.22), _at(Vector3(-0.28, -0.3, -0.5)), b)
			Data.add_box(la, Vector3(0.2, 0.6, 0.22), _at(Vector3(0.28, -0.3, 0.5)), b)
			Data.add_box(lb, Vector3(0.2, 0.6, 0.22), _at(Vector3(0.28, -0.3, -0.5)), b)
			Data.add_box(lb, Vector3(0.2, 0.6, 0.22), _at(Vector3(-0.28, -0.3, 0.5)), b)
		"floater":
			Data.add_box(body, Vector3(0.8, 0.8, 0.8), _at(Vector3(0, 1.0, 0)), a)
			Data.add_box(body, Vector3(0.2, 0.16, 0.06), _at(Vector3(-0.2, 1.08, -0.42)), e)
			Data.add_box(body, Vector3(0.2, 0.16, 0.06), _at(Vector3(0.2, 1.08, -0.42)), e)
			Data.add_box(body, Vector3(0.3, 0.5, 0.3), _at(Vector3(0, 0.4, 0.1)), b)
			pa = Vector3(-0.4, 1.25, 0.1)
			pb = Vector3(0.4, 1.25, 0.1)
			Data.add_box(la, Vector3(0.7, 0.08, 0.5), _at(Vector3(-0.35, 0, 0)), b)
			Data.add_box(lb, Vector3(0.7, 0.08, 0.5), _at(Vector3(0.35, 0, 0)), b)
		_:
			Data.add_box(body, Vector3(1.0, 0.9, 0.55), _at(Vector3(0, 1.45, 0)), a)
			Data.add_box(body, Vector3(0.55, 0.5, 0.5), _at(Vector3(0, 2.15, 0)), b)
			Data.add_box(body, Vector3(0.34, 0.1, 0.06), _at(Vector3(0, 2.2, -0.27)), e)
			pa = Vector3(0, 1.4, 0)
			pb = Vector3(0, 1.4, 0)
			# 左臂 + 右腿一组，右臂 + 左腿一组
			Data.add_box(la, Vector3(0.34, 1.0, 0.36), _at(Vector3(-0.68, -0.1, 0)), b)
			Data.add_box(la, Vector3(0.38, 1.0, 0.4), _at(Vector3(0.26, -0.9, 0)), a)
			Data.add_box(lb, Vector3(0.34, 1.0, 0.36), _at(Vector3(0.68, -0.1, 0)), b)
			Data.add_box(lb, Vector3(0.38, 1.0, 0.4), _at(Vector3(-0.26, -0.9, 0)), a)
	var out := [body.commit(), la.commit(), lb.commit(), pa, pb]
	_mesh_cache[key] = out
	return out


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	_body.scale = Vector3.ONE * _size
	_top = (2.5 if def["shape"] == "brute" else 1.7) * _size
	_mid = (1.5 if def["shape"] == "brute" else 0.95) * _size
	var key := str(def.get("elite_model", "")) if elite else ""
	if key == "":
		key = str(def.get("model", ""))
	if model_key != "":
		key = model_key
	if key == "-":
		pass      # 身体由外部挂（ex_worm.gd）
	elif key == "" or not _build_model(key):
		_build_blocks()
	_fit_body()
	_build_aura()
	# 头顶红条原本就在空渲染层，血量由 target_tag.gd 显示，省掉每只怪的隐藏节点和资源。
	if (boss or elite) and Vfx.font != null:
		_tag = Label3D.new()
		_tag.text = tag_text if tag_text != "" else "%s  Lv.%d" % [display_name, lv]
		_tag.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("title")      # 2026-12-08 晴空漫画风：得意黑 + 粗墨边，Boss 黄字、精英白字（原来是橙色毛笔字，近了糊半屏）
		_tag.font_size = 64
		_tag.pixel_size = 0.0058 if boss else 0.0042
		_tag.outline_size = 18
		_tag.outline_modulate = Color("161a26")
		_tag.modulate = Color("ffd23c") if boss else Color.WHITE
		_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_tag.no_depth_test = true
		_tag.position.y = top_y() + 0.9
		add_child(_tag)


## 资源库模型：按体型缩到合适大小、脚踩地（浮空的抬到半空），接上动画
func _build_model(key: String) -> bool:
	_model = Models.place(key, _body, Models.shadows)
	if _model.is_empty():
		return false
	var root: Node3D = _model["root"]
	var bb: AABB = _model["aabb"]
	var own_elite := elite and def.has("elite_model")
	# mh：包围盒里真正算身高的比例（翅膀 / 尾巴甩得很高的模型用）；mk：额外放大
	var h := bb.size.y * float(def.get("elite_mh" if own_elite else "mh", 1.0))
	var fit: Array = FIT[str(def["shape"])]
	var k := minf(float(fit[0]) / maxf(h, 0.01), float(fit[1]) / maxf(maxf(bb.size.x, bb.size.z), 0.01))
	k *= float(def.get("elite_mk" if own_elite else "mk", 1.0))
	var lift := maxf(1.0 - h * k * 0.5, 0.0) if def["shape"] == "floater" else 0.0
	root.scale = Vector3.ONE * k
	root.position.y = -bb.position.y * k + lift
	_top = (lift + h * k) * _size
	_mid = (lift + h * k * 0.52) * _size
	_anim = _model["anim"]
	_clips = _model["clips"]
	_overlay = ShaderMaterial.new()
	_overlay.shader = BOSS_OVERLAY if boss else OVERLAY
	_overlay.set_shader_parameter("tint", (def["cols"] as Array)[2])
	_overlay.set_shader_parameter("rim", 0.6 if boss else (0.5 if elite else 0.0))
	_set_overlay(boss or elite)
	return true


func _set_overlay(on: bool) -> void:
	if _overlay == null or on == _overlay_on:
		return
	_overlay_on = on
	for mi: MeshInstance3D in _model["meshes"]:
		mi.material_overlay = _overlay if on else null


## 精英 / Boss 脚下的法阵（浮空的不画：离地太远）
func _build_aura() -> void:
	if not (boss or elite) or _float:
		return
	_ring = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var r := (2.6 if boss else 1.7) * _size
	pm.size = Vector2(r * 2.0, r * 2.0)
	_ring.mesh = pm
	var rm := ShaderMaterial.new()
	rm.shader = RING
	rm.set_shader_parameter("tint", (def["cols"] as Array)[2])
	rm.set_shader_parameter("power", 1.1 if boss else 0.8)
	rm.set_shader_parameter("spokes", 8.0 if boss else 5.0)
	_ring.material_override = rm
	_ring.position.y = 0.12
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


## 按当前状态放动画：闲逛走 / 追击跑 / 蓄势到出手放一遍攻击 / 硬直和被打飞放受击；spd = 实际移动速度
# 2026-12-11 PK-01：怪的动画省帧（手机 / 网页）—— 镜头背后的不动、24 米外的一秒动 20 次。
# 骨骼每动一次要重算一遍再传给显卡，二十只怪一起动，网页上光这个就 2 毫秒多
const ANIM_LOD := 24.0
var _anim_us := 0
var _clip_now := ""            # 正循环着的片段；出招 / 受击时清空
var _rate_now := -1.0
var _unseen := false           # 手机档：在画面左右两侧或背后，看不见
# NET-01 的隔帧省算只给手机 / 网页。Vfx.lite 不够：电脑选了低 / 中 / 高档它也开着，那边照旧每帧算
static var _lean: bool = OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")

func _drive_anim(spd: float) -> void:
	if _anim == null:
		return
	var near := player == null or global_position.distance_squared_to(player.global_position) < ANIM_RANGE * ANIM_RANGE
	var manual := false
	var gap_us := 48000
	_unseen = false
	if near and Vfx.lite and not boss and player != null and player.cam != null:
		var c3: Camera3D = player.cam.cam
		var cv := global_position - c3.global_position
		var cd2 := cv.length_squared()
		if cd2 > 100.0:
			if cv.dot(c3.global_basis.z) > 2.0:
				near = false
			elif _lean and state != S.WIND and state != S.STRIKE and state != S.SLAM and HeroSkin.off_view(self, 4.0):
				near = false      # 画面两侧外面的也停；正要扑过来的不停
			_unseen = not near
		manual = cd2 > ANIM_LOD * ANIM_LOD
		if _lean and cd2 > 1024.0:
			gap_us = 64000 if cd2 < 2025.0 else 96000      # 32 米外（十几个像素高）一秒十五次，45 米外一秒十次
	_gap_now = gap_us if manual and near else 0
	if near and (_anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL) != manual:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if manual else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_anim_us = Time.get_ticks_usec()
	if _anim.active != near:
		_anim.active = near
		_anim_us = 0      # 刚转进画面 / 走近：隔帧推的这一帧就推，别先露一下旧姿势
	if not near:
		return
	var role := "idle"
	var rate := 1.0
	var once := false
	match state:
		S.IDLE:
			if spd > 0.5:
				role = "walk"
				rate = clampf(spd / 2.2, 0.6, 1.8)
		S.CHASE:
			if spd > 1.0:
				role = "run"
				rate = clampf(spd / maxf(_spd, 1.0), 0.6, 1.3)
		S.WIND, S.STRIKE, S.SLAM:
			role = "attack"
			once = true
		S.STUN, S.BLOWN:
			role = "hurt"
			once = true
	if not _clips.has(role):
		role = "idle"
		once = false
		rate = 1.0
	if not _clips.has(role):
		return
	var clip := str(_clips[role])
	if once:
		var fresh := _anim_dirty or state != _anim_state
		# 攻击动画横跨蓄势 + 出手两段：从蓄势进到出手不重放
		if fresh and not (role == "attack" and _anim_role == "attack" and state == S.STRIKE):
			var span := 1.0
			if role == "attack":
				span = 1.3 if state == S.SLAM else (1.1 if boss else 0.95)
				span = clampf(_anim.get_animation(clip).length / span, 0.6, 2.6)
			_anim.speed_scale = 1.0
			_rate_now = 1.0
			_clip_now = ""
			_anim.play(clip, 0.08, span)
			_anim.seek(0.0, true)
	else:
		if _clip_now != clip or not _anim.is_playing():
			_clip_now = clip
			if _anim.current_animation != clip:
				_anim.play(clip, 0.2)
		if absf(rate - _rate_now) > 0.004:
			_rate_now = rate
			_anim.speed_scale = rate
	_anim_state = state
	_anim_role = role
	_anim_dirty = false
	_step_anim()


var _gap_now := 0              # 隔多久推一次（微秒）；0 = 不归自己推

func _step_anim() -> void:
	if _gap_now <= 0:
		return
	var now := Time.get_ticks_usec()
	if now - _anim_us > _gap_now:
		_anim.advance(minf(float(now - _anim_us) * 1.0e-6, 0.12))
		_anim_us = now


## 死了：身体留在原地（有死亡动画的接着倒下），整身变成彩色闪烁的纯色剪影、被电子干扰一块块分解掉
## （本体照常马上删掉，掉落 / 结算不等它）。返回 false = 没放（不在场景里 / 特效全关），调用方退回老的爆点。
## 2026-12-15 负责人给了参考录屏：「彩色闪烁，电子分解消融的死亡表现」—— 效果在 scripts/glitch_death.gd + shaders/glitch_death.gdshader，
## 普通怪 0.62 秒、首领 0.78 秒尸身没了；方块造型的怪（没有模型 / 没有死亡动画）也走这一套。
## 以前（2026-11-30）是：乘法压暗成墨灰（creature_dead）→ 0.2 秒往地里一塌 + 一小股灰尘，另有像素爆点 + 方块碎屑。
## 仍然守着那次的要求：「死亡动画不要太长了，让人以为还没死」—— 挨最后一下的当帧就变色，动画 1.8 倍速。
const CORPSE_SPEED := 1.8
func _leave_corpse() -> bool:
	if not is_inside_tree() or Vfx.mute >= 2:
		return false
	var holder := Node3D.new()
	get_parent().add_child(holder)
	holder.global_transform = global_transform
	_body.rotation.x = 0.0
	_body.position = Vector3.ZERO
	_body.scale = Vector3.ONE * _size
	_body.reparent(holder, true)
	_overlay_on = false
	if _anim != null and _clips.has("death"):
		var clip := str(_clips["death"])
		_anim.active = true
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_anim.speed_scale = CORPSE_SPEED
		_anim.play(clip, 0.05)
		_anim.seek(0.0, true)
	var p := holder.global_position
	var gy := minf(p.y, _ground(p.x, p.z))
	if p.y - gy > 0.01:
		var tw := holder.create_tween()
		if not _float:
			tw.tween_property(holder, "global_position:y", gy, 0.15)
		else:
			tw.tween_property(holder, "global_position:y", gy, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	GlitchDeath.play(holder, _body, {"size": _size, "height": _top, "big": boss})
	return true


func _build_blocks() -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = Color.WHITE
	m.emission_energy_multiplier = 0.0
	m.set_meta("glow", false)
	if elite:
		# 精英：整身泛着发光色
		var ec: Color = (def["cols"] as Array)[2]
		m.emission = ec
		m.emission_energy_multiplier = 0.55
		m.set_meta("glow", true)
	_mats.append(m)
	var ms := _meshes(def)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = ms[i]
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 0:
			_body.add_child(mi)
		else:
			var piv := Node3D.new()
			piv.position = ms[2 + i]
			_body.add_child(piv)
			piv.add_child(mi)
			_legs.append(piv)


func top_y() -> float:
	return _top


# ---------- 查询（三套战斗共用的接口） ----------

func is_alive() -> bool:
	return state != S.DEAD


func is_hostile() -> bool:
	return state != S.IDLE and state != S.DEAD


## 飞剑阵（Q，sword_manager.gd 的 _fair）见了就打：怪不用等它先动手
func sword_prey() -> bool:
	return true


func is_broken() -> bool:
	return false


func is_airborne() -> bool:
	return state == S.BLOWN or _float


func is_downed() -> bool:
	return false


func is_launched() -> bool:
	return state == S.BLOWN


func velocity() -> Vector3:
	return _vel


func center() -> Vector3:
	return global_position + Vector3(0.0, _mid, 0.0)


func aim_point() -> Vector3:
	return center()


func hit_radius() -> float:
	return maxf(_size - 1.0, 0.0) * 0.8


## 量身体的长宽：有模型的照待机姿势的包围盒（角上是空的，水平方向收一成半）；方块造型按体型给个大概
func _fit_body() -> void:
	if not _model.is_empty():
		var root: Node3D = _model["root"]
		var bb: AABB = root.transform * (_model["aabb"] as AABB)
		_half_x = maxf(bb.size.x * 0.5 * 0.85 * _size, 0.3)
		_half_z = maxf(bb.size.z * 0.5 * 0.85 * _size, 0.3)
		var c := bb.get_center()
		_body_off = Vector2(c.x, c.z) * _size
		return
	match str(def["shape"]):
		"beast":
			_half_x = 0.45 * _size
			_half_z = 0.95 * _size
		"brute":
			_half_x = 0.65 * _size
			_half_z = 0.5 * _size
		_:
			_half_x = 0.5 * _size
			_half_z = 0.5 * _size


## 从 from（世界坐标）那个方向看过来，身体表面离脚底原点的水平距离（米）：把身体当成一个按朝向摆的椭圆。
## 主角贴身出手站多远、瞬移落在哪儿（air_melee.gd 的 _gap）、地面挥砍够不够得着（player_melee.gd）、自己追到多近都问它。
## 被打飞翻滚着的时候按最长的那一边算
func body_reach(from: Vector3) -> float:
	var big := maxf(_half_x, _half_z)
	if state == S.BLOWN or state == S.DEAD:
		return big
	var u := Vector2(from.x - global_position.x, from.z - global_position.z)
	if u.length_squared() < 1e-4:
		return big
	u = u.normalized().rotated(_facing)       # 世界 → 本地
	var ix := 1.0 / (_half_x * _half_x)
	var iz := 1.0 / (_half_z * _half_z)
	var a := u.x * u.x * ix + u.y * u.y * iz
	var b := u.x * _body_off.x * ix + u.y * _body_off.y * iz
	var c := _body_off.x * _body_off.x * ix + _body_off.y * _body_off.y * iz - 1.0
	var disc := b * b - a * c
	if disc <= 0.0:
		return big
	return maxf((b + sqrt(disc)) / a, 0.3)


## 不让主角和自己的身体叠在一起（怪没有物理碰撞体，全靠这里兜底）：主角进了「身体表面 + PERSONAL」以内、上下也对得上，就分开。
##   1 是自己这一帧往里拱进去的（追击、扑击冲过头）：把拱进去的那一截退回来 —— 扑击因此停在人身前，不再整个身子压上去；
##   2 剩下的（主角自己往里走 / 本来就叠着）：小怪让开；首领 / 精英沉，让不动，把主角往外推（每帧只挪一部分，不会一下弹开）。
## 主角化作遁光 / 闪现途中是穿过去的，不管。联机木偶的位置听房主的，只推主角。mv = 自己这一帧挪了多少
func _keep_apart(cdt: float, mv: Vector3) -> void:
	if state == S.DEAD or state == S.BLOWN or player == null or player.dead or player.dun_active or player.is_dashing():
		return
	var pp := player.global_position
	if pp.y > global_position.y + _top + 0.2 or pp.y + 1.8 < global_position.y - 0.2:
		return
	var d := Vector3(pp.x - global_position.x, 0.0, pp.z - global_position.z)
	var dl := d.length()
	var need := body_reach(pp) + PERSONAL
	if dl >= need:
		return
	var out := d / dl if dl > 0.05 else Basis(Vector3.UP, _facing) * Vector3.FORWARD
	var over := need - dl
	if not puppet:
		var undo := minf(maxf(mv.dot(out), 0.0), over)
		global_position -= out * undo
		over -= undo
		if undo > 0.0 and _vel.dot(out) > 0.0:
			_vel -= out * _vel.dot(out)        # 往人身上去的那部分速度也收掉（扑击的余势不再接着往里顶）
	if over <= 0.001:
		return
	var step := minf(over, 14.0 * cdt + over * 0.3)
	if boss or elite or puppet:
		# 推主角：脚底贴着地面时直接测会被地面挡住，抬一点再测前面有没有墙
		var xf := player.global_transform
		xf.origin.y += 0.08
		if not player.test_move(xf, out * step):
			player.global_position += out * step
	elif not block_fn.is_valid() or not bool(block_fn.call(global_position, global_position - out * step)):
		global_position -= out * step


## 挡墙（只有设了 block_fn 才调）：这一步 mv 撞墙就贴墙滑（只留 X 或只留 Z 那一半），都不行就停在原地；竖直分量照走
func _unblocked(mv: Vector3) -> Vector3:
	if absf(mv.x) < 1e-5 and absf(mv.z) < 1e-5:
		return mv
	var p := global_position
	if not bool(block_fn.call(p, p + mv)):
		return mv
	if absf(mv.x) > 1e-4 and not bool(block_fn.call(p, p + Vector3(mv.x, mv.y, 0.0))):
		_vel.z = 0.0
		return Vector3(mv.x, mv.y, 0.0)
	if absf(mv.z) > 1e-4 and not bool(block_fn.call(p, p + Vector3(0.0, mv.y, mv.z))):
		_vel.x = 0.0
		return Vector3(0.0, mv.y, mv.z)
	_vel.x = 0.0
	_vel.z = 0.0
	_wander_t = minf(_wander_t, 0.3)      # 闲逛撞墙：早点换个方向
	return Vector3(0.0, mv.y, 0.0)


func blade_hand() -> Vector3:
	return center()


func blade_tip() -> Vector3:
	return center() + Basis(Vector3.UP, _facing) * Vector3(0.0, 0.0, -1.2 * _size)


func chip_colors() -> Array:
	var cols: Array = def["cols"]
	return [cols[0], cols[0], cols[1], cols[2]]


func hp_ratio() -> float:
	return hp / hp_max


func posture_ratio() -> float:
	return 0.0


func state_name() -> String:
	match state:
		S.WIND, S.SLAM:
			return "蓄势"
		S.STRIKE:
			return "扑击"
		S.STUN:
			return "硬直"
		S.BLOWN:
			return "击飞"
		S.RECOVER:
			return "破绽"
	return "游荡" if state == S.IDLE else "追击"


func begin_deathblow() -> void:
	pass


func deathblow_hit(_dir: Vector3) -> void:
	pass


func _ground(x: float, z: float) -> float:
	return float(floor_fn.call(x, z)) if floor_fn.is_valid() else 0.0


# 手机 / 网页：没怎么挪窝的怪不每帧问脚下多高（一次要查地形 + 楼体格子，很贵）。坡上挪 5 厘米、平地上挪 15 厘米、
# 离主角 30 米外挪 30 厘米就重问，站着不动的六帧问一次（地面会被炸塌）。离目标 8 米内的、扑击、被打飞和首领照旧每帧问
var _gy := 0.0
var _gy_flat := false          # 上两次问到的一样高
var _gy_at := Vector3.INF
var _gy_n := 0

func _ground_lazy(p: Vector3, dist: float, far: bool) -> float:
	# 上一帧迈步前探路（_open_to）问的就是这一点：接着用，不问第二遍
	if _gy_step:
		_gy_step = false
		if p.x == _gy_at.x and p.z == _gy_at.z and absf(p.y - _gy_at.y) < 0.2 and state != S.BLOWN:
			return _gy
	if _lean and Vfx.lite and not boss and dist > 8.0 and state != S.STRIKE and state != S.BLOWN:
		_gy_n -= 1
		if _gy_n > 0 and absf(p.y - _gy_at.y) < 0.2:
			var dx := p.x - _gy_at.x
			var dz := p.z - _gy_at.z
			if dx * dx + dz * dz < (0.09 if far else (0.0225 if _gy_flat else 0.0025)):
				return _gy
	_gy_n = 6
	_gy_at = p
	var was := _gy
	_gy = _ground(p.x, p.z)
	_gy_flat = absf(_gy - was) < 0.001
	return _gy


# 手机 / 网页：迈步前问落点脚下多高，不高出一截就是走得过去；高了、步子大的才走挡墙那条路细问。
# 这里问得比挡墙宽（头顶多看半米），它说通就一定通。问到的高度留给下一帧落脚用
var _gy_step := false

func _open_to(p: Vector3, step: Vector3) -> bool:
	var l2 := step.x * step.x + step.z * step.z
	if l2 < 1.0e-4:
		return true
	if l2 > 0.25:
		return false
	var q := p + step
	var h := _ground(q.x, q.z)
	if h - p.y > 1.0:
		return false
	_gy_flat = absf(h - _gy) < 0.001
	_gy = h
	_gy_at = Vector3(q.x, p.y, q.z)
	_gy_n = 6
	_gy_step = true
	return true


## 叫声按模型分九个家族（assets/audio/sfx/mob_<家族>_alert / attack / die）。没写的按体型兜底
const VOICE := {"crystal_imp": "crystal", "rune_imp": "crystal", "crystal_golem": "giant", "void_apostle": "void", "eye_small": "void", "phantom_swift": "void",
		"mech_claw": "mech", "mech_gunner": "mech", "mech_hunter": "mech", "mech_welder": "mech", "raptor_mech": "mech", "wolf_grey": "beast", "wolf_sand": "beast",
		"wolf_void": "beast", "fox_void": "beast", "panther_void": "beast", "black_dragon": "beast", "bull_king": "beast", "bat": "bat", "bat_void": "bat",
		"bee": "bat", "firefly": "bat", "scorpion": "shell", "crystal_scorpion": "shell", "stone_giant": "giant", "ice_guard": "giant", "lava_giant": "giant",
		"sand_guard": "giant", "void_merc": "human", "butcher": "human", "sand_raider": "human", "zombie": "human", "scarecrow": "human", "gel_mutant": "gel"}
static var _alert_ms := 0      # 一群怪同时发现主角：隔开一点叫，别糊成一片
var _voice := ""


## 放一声自己家族的叫声（kind = alert / attack / shot / die）：离镜头越远越小
func _cry(kind: String, db := 0.0) -> void:
	if _voice == "":
		var key := str(def.get("elite_model", "")) if elite else ""
		if key == "":
			key = model_key if model_key != "" else str(def.get("model", ""))
		_voice = str(VOICE.get(key, "giant" if bool(def.get("big", false)) else ("beast" if str(def.get("shape", "")) == "beast" else "human")))
	var nm := "mob_%s_%s" % [_voice, kind]
	if kind == "shot" and not Sfx.has(nm):
		nm = "mob_%s_attack" % _voice
	Sfx.play_at(nm, center(), db, 1.0 if not elite else 0.9, 16.0, 90.0)


func _enter(s: S, dur := 0.0) -> void:
	if s == S.CHASE and state == S.IDLE and not boss:
		var now := Time.get_ticks_msec()
		if now - _alert_ms > 350:
			_alert_ms = now
			_cry("alert", -9.0)
		if elite:
			Sfx.play_at("mob_elite_spawn", center(), -8.0, 1.0, 20.0, 80.0)
	if _turn and s != S.WIND and s != S.STRIKE:
		_yield_turn(float(_rules[3]))      # 打完了 / 被打断：让给下一只
	state = s
	_t = 0.0
	if _gl_c > 0.0:      # 跟着走的那几帧还没结的时间：冷却照扣，新状态从零计
		_cd -= _gl_c
		_slam_cd -= _gl_c
		_gl_c = 0.0
		_gl_dt = 0.0
	_gl_left = 0
	_dur = dur
	_anim_dirty = true


## 让出出手机会。rest = 下一只至少再等多久
func _yield_turn(rest: float) -> void:
	_turn = false
	Turns.give(self, _tkey, rest)


## 现在追的是谁（名单的键）
func _prey_id() -> int:
	return decoy.get_instance_id() if _target_valid() else player.get_instance_id()


## 轮到我出手没有：到了出手间隔、离得不太远，就去要一次机会
func _my_turn(dist: float) -> bool:
	if boss:
		return true
	if _turn:
		if Time.get_ticks_msec() - _turn_ms > Turns.HOLD:
			_yield_turn(0.0)      # 追了半天够不着：让别人来
			_cd = 1.0
		return _turn
	if _cd <= 0.0 and dist < (26.0 if _ranged else 14.0) and Turns.take(self, _tkey, lv):
		_turn = true
		_turn_ms = Time.get_ticks_msec()
	return _turn


## 没轮到：停在外圈，面朝着人慢慢绕，和同伙拉开
func _circle(fdir: Vector3, gap: float, cdt: float) -> Vector3:
	_side_t -= cdt
	if _side_t <= 0.0:
		_side_t = randf_range(1.8, 4.0)
		_side = 1.0 if randf() < 0.5 else -1.0
	var ring: float = Turns.RING_FAR if _ranged else Turns.RING
	var back := clampf((gap - ring) / 2.0, -0.45 if _cd > 0.0 else 0.0, 1.0)      # 刚打完的退回外圈；别的站住不退，人走过来照样打得着
	var side := Vector3(-fdir.z, 0.0, fdir.x) * _side * 0.22 * clampf(1.5 - absf(back), 0.0, 1.0)
	return (fdir * back + side + Turns.apart(self, _tkey, 3.2) * 0.5).limit_length(1.0) * _spd


# ---------- 受击 ----------

## 被飞剑对波的空间波动震开（Boss 纹丝不动）
func blast_away(from: Vector3, spd: float) -> void:
	if state == S.DEAD or boss:
		return
	var d := center() - from
	d = (Vector3(d.x, 0.0, d.z).normalized() + Vector3.UP * 0.3).normalized() if d.length_squared() > 0.01 else Vector3.UP
	_enter(S.BLOWN, 0.9)
	_vel = d * spd
	_flash = 0.6


## 联机：主人发来的最新状态
func net_push(pos: Vector3, yaw: float, hp_r: float, st: int) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_stale = 0.0
	hp = hp_r * hp_max
	state = st as S


## 联机：主人说它死了
func net_die() -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	var cols: Array = def["cols"]
	if not _leave_corpse():
		Vfx.death_burst(center(), cols[2])
		Vfx.debris(center(), Vector3.UP, chip_colors(), (26 if boss else 12) / (2 if _anim != null else 1), 7.0, 1.6 * _size)
	if boss:
		Sfx.play_at("boss_sf_die", center(), 0.0, 1.0, 40.0, 300.0)
	else:
		_cry("die", -5.0)
	queue_free()


## 联机：别人打在我名下这只怪上的伤害（已经按对方的等级换算过）
func net_damage(dmg: float, dir: Vector3, heavy: bool, launch: String, kb: float) -> void:
	if state == S.DEAD or puppet:
		return
	_take_raw(dmg, dir, heavy, "ally")
	if state == S.DEAD:
		return
	if state == S.IDLE:
		_enter(S.CHASE)
	if boss:
		return
	if launch != "":
		_enter(S.BLOWN, 1.6)
		_vel = dir * kb * 0.8
	elif state != S.BLOWN:
		_enter(S.STUN, 0.35)
		_vel = Vector3(dir.x, 0.0, dir.z) * minf(kb, 4.0)


func _tick_puppet(dt: float) -> void:
	_net_stale += dt
	if _net_stale > 1.5:
		queue_free()   # 主人不再发它了（走远回收 / 主人离开）
		return
	var before := global_position
	global_position = global_position.lerp(_net_pos, 1.0 - exp(-12.0 * dt)) if global_position.distance_to(_net_pos) < 25.0 else _net_pos
	_facing = lerp_angle(_facing, _net_yaw, 1.0 - exp(-10.0 * dt))
	rotation.y = _facing
	var spd := global_position.distance_to(before) / maxf(dt, 1e-3)
	_phase += dt * (4.0 + spd * 1.2)
	var sw := sin(_phase) * clampf(spd / maxf(_spd, 1.0), 0.0, 1.0)
	for i in _legs.size():
		if _float:
			_legs[i].rotation.z = sin(_phase * 2.0) * 0.6 * (1.0 if i == 0 else -1.0)
		else:
			_legs[i].rotation.x = sw * (0.7 if i % 2 == 0 else -0.7)
	_body.scale = Vector3.ONE * _size
	_body.position = Vector3.ZERO
	_apply_punch(dt)
	_tick_flash(dt)
	_drive_anim(spd)


## 区域的轮廓光：暗的区域里、离主角不远的怪都勾上（强度 / 颜色变了才改着色器参数）
func _tick_edge() -> void:
	if _overlay == null:
		return
	var want := 0.0
	if look_rim > 0.02 and (player == null or global_position.distance_squared_to(player.global_position) < EDGE_RANGE * EDGE_RANGE):
		want = look_rim
	if absf(want - _edge) > 0.02 or (want == 0.0 and _edge != 0.0):
		_edge = want
		_overlay.set_shader_parameter("edge", _edge)
		_set_overlay(_flash > 0.0 or boss or elite or _edge > 0.0)
	if _edge > 0.0 and not look_rim_col.is_equal_approx(_edge_col):
		_edge_col = look_rim_col
		_overlay.set_shader_parameter("edge_col", _edge_col)


var _glow_now := -1.0

func _tick_flash(dt: float) -> void:
	if look_rim > 0.02 or _edge != 0.0:
		_tick_edge()
	if _hit != null:
		_hit.tick(dt, [_overlay] if _overlay != null else [])
		if _overlay != null and _hit.glow != _glow_now:
			_glow_now = _hit.glow
			_overlay.set_shader_parameter("flash", _glow_now)
	if _flash <= 0.0:
		return
	_flash = maxf(_flash - dt * FLASH_DECAY, 0.0)
	if _overlay != null and not boss:
		_set_overlay(_flash > 0.0 or boss or elite or _edge > 0.0)
		_overlay.set_shader_parameter("flash", _flash)
	for m in _mats:
		if not bool(m.get_meta("glow")):
			# 方块造型：同样先白后红
			m.emission = HIT_COL if boss else HIT_COL.lerp(Color.WHITE, smoothstep(0.62, 1.0, _flash))
			m.emission_energy_multiplier = _flash * (0.3 if boss else 1.3)


## 马上盯上主角（导演刷出来的怪不用等主角走近）
func alert() -> void:
	if state == S.IDLE:
		_enter(S.CHASE)
		home = player.global_position if not anchor.is_finite() else anchor


func _target_valid() -> bool:
	return decoy != null and is_instance_valid(decoy) and bool(decoy.call("is_alive"))


## 别的修士打过来的伤害（不走主角的换算）
func sim_damage(dmg: float, dir: Vector3, from: Node3D) -> void:
	if state == S.DEAD:
		return
	if puppet:
		# 别人名下的怪：把这一下发给主人结算（AI 队友帮着打别人的怪）
		hit_kick(dir, -1)
		net_hit.call(self, {"dmg": dmg, "dir": dir, "raw": true})
		return
	decoy = from
	slain_by_rival = not bool(from.get("ally"))   # AI 队友打死的算主角这队的（照常给经验、掉落）
	_take_raw(dmg, dir, false, "ally")
	slain_by_rival = false
	if state == S.DEAD:
		return
	if state == S.IDLE:
		_enter(S.CHASE)
	if not boss and state != S.BLOWN and state != S.STRIKE:
		_enter(S.STUN, 0.25)
		_vel = Vector3(dir.x, 0.0, dir.z) * 2.0


## arena_free：不问首领大脑「主角站在战斗区外打的不算」那一条（2026-12-15 苍鸿 R 无量剑海：飞远了放也要打得到首领，info 带 arena_free）
func _take(dmg: float, dir: Vector3, heavy: bool, arena_free := false) -> void:
	decoy = null
	if not arena_free and brain != null and player != null and brain.has_method("accept_hit") and not bool(brain.call("accept_hit", player.global_position)):
		return
	Gear.crit_flag = false
	Gear.hit_heavy = heavy
	var v := float(dmg_in.call(dmg)) if dmg_in.is_valid() else dmg
	var crit := Gear.crit_flag      # 2026-12-10 装备：raid_manager.player_dmg_vs 掷出了暴击
	Gear.crit_flag = false
	_take_raw(v, dir, heavy, "me", crit)


## src：谁打的（"me" 主角 / "ally" AI 道友、对手修士、联机别人 / "" 摔地这类）——定飘字的档位和颜色
func _take_raw(dmg: float, dir: Vector3, heavy: bool, src := "", crit := false) -> void:
	if brain != null and brain.has_method("filter_damage"):
		dmg = float(brain.call("filter_damage", dmg))
		if dmg <= 0.0:
			return
	var frac := dmg / maxf(hp_max, 1e-3)
	hp = maxf(hp - dmg, 0.0)
	_last_src = src
	if boss and src == "me":
		set_meta("my_hit", true)      # 2026-12-15 首领遗藏每人一份：主角打过它（raid_manager._xb_joined）
	var o := {"heavy": heavy, "src": src, "kill": hp <= 0.0 and src == "me", "frac": frac if not boss else 0.0, "key": get_instance_id()}
	if src == "me" and player != null:
		if player.ult != null and player.ult.active:
			o["ult"] = true          # R 大罡剑阵
		elif player.air != null and player.air.awake_t > 0.0:
			o["heavy"] = true        # 觉醒中：拳脚至少按重击档（觉醒招本身由 kit_base 标成大招）
	# 2026-12-14：暴击只管告诉飘字（o.crit）——档位（至少高伤档）、专用的黄橙色和数字上那枚「暴击」签都在 dmg_pop.gd 里定；
	# 以前这里自己升档 + 在头上另飘一行小字「暴击」（和数字不是一体，用户：「没有特殊的标记」）
	o["crit"] = crit and src == "me"
	var tier := DmgPop.tier_for(dmg, o)
	o["tier"] = tier
	Vfx.damage_number(center() + Vector3(0, 0.6 * _size, 0), dmg, Color(1.0, 0.85, 0.5) if heavy else Color.WHITE, o)
	hit_kick(dir, tier)
	if hp <= 0.0:
		_die(dir)


## 挨打的样子：颜色闪（先白后红）+ 身子一扁一晃 + 打中处一点碎块（木偶挨打也调：本地马上有反馈，不等主人回包）。
## tier：飘字档（-1 别人打的 … 3 大招），越高越狠
func hit_kick(dir: Vector3, tier := 0) -> void:
	if state == S.DEAD and not puppet:
		return
	_flash = 1.0
	var k: float = float([0.45, 0.7, 1.0, 1.2, 1.4][clampi(tier + 1, 0, 4)]) * (0.45 if boss else (0.75 if elite else 1.0))
	_punch = maxf(_punch, k)
	var fd := Vector3(dir.x, 0.0, dir.z)
	_punch_dir = fd.normalized() if fd.length_squared() > 1e-4 else Vector3.ZERO
	if boss and is_inside_tree():
		if _hit == null:
			_hit = BkHit.new()
		var to := -_punch_dir if _punch_dir != Vector3.ZERO else Vector3.BACK
		var hr := clampf(1.1 * _size, 1.0, 4.0)
		_hit.add(self, center() + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.4), randf_range(-0.3, 0.3)) * hr, to, hr, clampf(0.3 + 0.25 * float(tier), 0.2, 1.0), tier >= 0)
	if Vfx.mute >= 1 or tier < 0 or not is_inside_tree():
		return
	if Vfx.lite and Engine.get_process_frames() == _kick_frame:
		return     # 手机档：同一帧被一刀砍中好几只，只给第一只喷碎块
	_kick_frame = Engine.get_process_frames()
	var c := center() - _punch_dir * minf(body_reach(center() - _punch_dir * 4.0), 0.9 * _size)
	Vfx.debris(c, -_punch_dir + Vector3.UP * 0.6, chip_colors(), 3 + tier * 2, 4.0 + float(tier), 0.8 + 0.1 * float(tier))
	if tier >= 2:
		Vfx.glint(c, Color.WHITE.lerp((def["cols"] as Array)[2], 0.3), 0.7 * maxf(_size, 1.0) * (1.0 if tier == 2 else 1.4))


static var _kick_frame := -1


## 身子按 _punch 一扁、往受力方向一晃（调用前这一帧的 _body.scale / position 已经写好）
func _apply_punch(cdt: float) -> void:
	if _punch <= 0.0:
		return
	var p := _punch * _punch
	_body.scale *= Vector3(1.0 + 0.16 * p, 1.0 - 0.14 * p, 1.0 + 0.16 * p)
	var local := global_transform.basis.inverse() * _punch_dir
	var j := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.05 * p
	_body.position += (local * 0.22 * p + j) * _size
	_punch = maxf(_punch - cdt * 7.0, 0.0)


## 地面近战 / 飞剑 / 法术
func receive_hit(_attacker: Node3D, info: Dictionary) -> int:
	if state == S.DEAD:
		return -1
	if puppet:
		net_hit.call(self, info)
		hit_kick(info.get("dir", Vector3.FORWARD) as Vector3, 1 if bool(info.get("heavy", false)) else 0)
		return 0
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var heavy: bool = info.get("heavy", false)
	_take(float(info.get("dmg", 10.0)), dir, heavy)
	if state == S.DEAD:
		return 0
	if state == S.IDLE:
		_enter(S.CHASE)
	if not boss and state != S.BLOWN:
		_enter(S.STUN, 0.45 if heavy else 0.3)
		_vel = Vector3(dir.x, 0.0, dir.z) * float(info.get("kb", 2.0))
	return 0


## 空战拳脚 / 重击：小怪可以被打飞，Boss 只吃伤害和短硬直
func air_hit(_attacker: Node3D, info: Dictionary) -> int:
	if state == S.DEAD:
		return -1
	if puppet:
		net_hit.call(self, info)
		hit_kick(info.get("dir", Vector3.FORWARD) as Vector3, 1 if bool(info.get("heavy", false)) else 0)
		return 0
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var heavy: bool = info.get("heavy", false)
	var launch: String = info.get("launch", "")
	_take(float(info.get("dmg", 10.0)), dir, heavy, bool(info.get("arena_free", false)))
	if state == S.DEAD:
		return 0
	if boss:
		if heavy and state != S.SLAM:
			_enter(S.STUN, 0.35)
		return 0
	if launch != "":
		_enter(S.BLOWN, 1.6)
		_vel = dir * float(info.get("kb", 20.0)) * 0.8
	else:
		_enter(S.STUN, float(info.get("stun", 0.4)))
		_vel = dir * float(info.get("kb", 3.0))
	return 0


func _die(dir: Vector3) -> void:
	_enter(S.DEAD)
	var cols: Array = def["cols"]
	if _last_src == "me" and not boss:
		Combat.hitstop(0.05)      # 2026-11-30 击杀顿一下（首领另有慢动作）
	var mid := center()
	var glitched := _leave_corpse()
	if not glitched:
		Vfx.death_burst(mid, cols[2])
		Vfx.debris(mid, dir + Vector3.UP * 0.4, chip_colors(), (26 if boss else 12) / (2 if _anim != null else 1), 7.0, 1.6 * _size)
	if boss:
		Sfx.play_at("boss_sf_die", mid, 1.0, 1.0, 40.0, 300.0)
	else:
		_cry("die", -4.0)
	if _last_src == "me":
		Sfx.play("kill", -5.0)      # 击败确认：只给主角自己打死的
	if boss:
		Vfx.shockwave(mid, Vector3.UP, cols[2], 3.0)
		Combat.slowmo(0.25, 0.25, 0.4)
	died.emit(self)
	queue_free()


# ---------- 打主角 ----------

## 返回 2 被弹反 / 瞬身 · 1 被挡 · 0 命中 · -1 无效
func _hit_player(dmg: float, heavy: bool, dir: Vector3, ranged: bool) -> int:
	if _target_valid():
		decoy.call("mob_hit", dmg, dir, self, heavy)
		if brain != null and brain.has_method("dealt"):
			brain.call("dealt", dmg)
		return 0
	if atk_out.is_valid():
		dmg = float(atk_out.call(dmg))
	var res := -1
	if player.st == Player.St.GROUND:
		res = player.melee.receive_attack(self, {"dmg": dmg, "heavy": heavy, "hit_pst": 10.0})
	elif player.st == Player.St.AIR:
		res = player.air.receive_attack(self, {"dmg": dmg, "heavy": heavy, "kb": 22.0 if heavy else 6.0, "dir": dir,
				"contact": player.center(), "ranged": ranged})
	if res == 0 and brain != null and brain.has_method("dealt"):
		brain.call("dealt", dmg)
	return res


func _fire(n: int) -> void:
	var cols: Array = def["cols"]
	var from := center() + Basis(Vector3.UP, _facing) * Vector3(0.0, 0.2, -0.8 * _size)
	var aim: Vector3 = (decoy.call("center") as Vector3) if _target_valid() else player.center() + player.velocity * 0.2
	var to := aim - from
	var d := to.normalized() if to.length_squared() > 0.01 else Vector3.FORWARD
	for i in n:
		var a := (float(i) - float(n - 1) * 0.5) * 0.22
		var mi := Vfx.persistent_sprite(cols[2], 2)
		_bolts.append([mi, from, d.rotated(Vector3.UP, a) * (26.0 + 2.0 * float(region)), 2.4])
	Vfx.cast_flash(from, cols[2], 0.6 * _size)
	_cry("shot", -7.0)


func _tick_bolts(dt: float) -> void:
	var i := _bolts.size() - 1
	while i >= 0:
		var b: Array = _bolts[i]
		var pos: Vector3 = b[1]
		var v: Vector3 = b[2]
		var life: float = float(b[3]) - dt
		var np := pos + v * dt
		var done := life <= 0.0
		if not done:
			var c: Vector3 = (decoy.call("center") as Vector3) if _target_valid() else player.center()
			if Geometry3D.get_closest_point_to_segment(c, pos, np).distance_to(c) < 0.9:
				if _hit_player(atk * 0.7, false, v.normalized(), true) != -1:
					Vfx.hit(c, v.normalized(), (def["cols"] as Array)[2], 0.8)
					done = true
		if done:
			(b[0] as Node).queue_free()
			_bolts.remove_at(i)
		else:
			b[1] = np
			b[3] = life
			Vfx.place_streak(b[0] as Node3D, np, v.normalized(), 1.4, 0.2)
		i -= 1


# ---------- 每帧 ----------

var _idle_acc := 0.0
var _idle_c := 0.0
var _idle_g := 0.0             # 这一轮里已经走掉的时间
var _idle_far := false         # 离主角 32 米外（只有手机 / 网页用）
# 手机 / 网页：没轮到出手、5 米外绕着 / 追着的怪，隔一帧（26 米外隔两帧）才想一次事；中间那几帧照探好的路往前走、照样转身，
# 位置和朝向仍是每帧动。挨打、换状态、顿帧、有闪光的当帧就回到逐帧
var _gl_left := 0              # 还能走几帧
var _gl_cap := 0.0             # 探好的路还够走多久
var _gl_dt := 0.0              # 这几帧攒下的时间，下次想事时补给各个计时
var _gl_c := 0.0
var _gl_v := Vector3.ZERO
var _gl_yaw := 0.0
var _gl_ask := false           # 近得可以要出手机会了
var _lane_c := 0.0             # 闲逛：探好的路还够走多久、那时候的速度
var _lane_v := Vector3.ZERO
var _lane_yaw := 0.0
var _yaw_now := INF            # 已经写进节点的朝向
var _body_busy := true         # 身子上一帧不在原样（蓄势下沉 / 受击一扁 / 浮动），要摆回去
var _body_tilt := true         # 身子还没转正
var _size_now := 0.0           # 身子现在按多大体型摆着（首领变身 / 复原会改 _size，要当帧跟上）

func _process(dt: float) -> void:
	# 2026-12-11 PK-01：30 米外闲逛的怪三帧想一次（错开；攒着的时间一起算，走得一样快）
	if state == S.IDLE and not puppet and brain == null and player != null and _bolts.is_empty():
		_idle_acc += dt
		if _lean and Vfx.lite:
			_idle_c = minf(_idle_c + Combat.cdt(dt), _idle_g + Combat.cdt(1.0))      # 三帧一轮，一轮最多算 1/30 秒：远处闲逛的快慢和原来一样
		if (Engine.get_process_frames() + get_instance_id()) % 3 != 0:
			if _idle_far:
				_step_anim()
				return
			if global_position.distance_squared_to(player.global_position) > 900.0:
				return
		elif _idle_far:
			# 手机 / 网页：探好的路没走完就只走这一步，走完（最多三分之一秒）再想事。发现距离最远二十几米，早晚一点不影响它认人
			var go := _idle_c - _idle_g
			if go <= _lane_c and not Combat.frozen() and global_position.distance_squared_to(player.global_position) > 900.0:      # 主角飞近了当帧就想事
				_idle_g += go
				_lane_c -= go
				global_position += _lane_v * go
				if absf(angle_difference(_facing, _lane_yaw)) > 0.01:
					_facing = lerp_angle(_facing, _lane_yaw, 1.0 - exp(-4.0 * go))
					_yaw_now = _facing
					rotation.y = _facing
				_step_anim()
				return
		_idle_far = _lean and Vfx.lite and not boss and _legs.is_empty() and global_position.distance_squared_to(player.global_position) > 1024.0
		dt = _idle_acc
	else:
		_idle_c = 0.0
		_idle_far = false
	_idle_acc = 0.0
	var mdt := Combat.cdt(dt)      # 这一帧要走的时间
	if _gl_left > 0:
		# 出手机会照样每帧问（隔帧问的话总被贴身的那只先抢到，出手会变密）；轮到了当帧就想事
		if _gl_ask and _cd - _gl_c - mdt <= 0.0 and Turns.take(self, _tkey, lv):
			_turn = true
			_turn_ms = Time.get_ticks_msec()
		if state == S.CHASE and not _turn and mdt <= _gl_cap and mdt > 0.0 and _flash <= 0.0 and _punch <= 0.0 and _bolts.is_empty() and not _target_valid():
			_gl_left -= 1
			_gl_cap -= mdt
			_gl_dt += dt
			_gl_c += mdt
			global_position += _gl_v * mdt
			_facing = lerp_angle(_facing, _gl_yaw, 1.0 - exp(-8.0 * mdt))
			if _facing != _yaw_now:
				_yaw_now = _facing
				rotation.y = _facing
			_step_anim()
			return
		_gl_left = 0
	var cdt := mdt + _gl_c         # 计时、加减速要走的时间
	if _idle_c > 0.0:
		cdt = _idle_c              # 攒了几轮的一起结；当中走过的那几步扣掉
		mdt = _idle_c - _idle_g
	_idle_c = 0.0
	_idle_g = 0.0
	if _gl_c > 0.0:
		dt += _gl_dt
		_gl_c = 0.0
		_gl_dt = 0.0
	_t += cdt
	_cd -= cdt
	_slam_cd -= cdt
	if not _bolts.is_empty():
		_tick_bolts(dt)
	if puppet:
		_tick_puppet(dt)
		return
	if state == S.DEAD or player == null:
		return
	# 技能大脑（ex_boss.gd，新图的首领才有）：0 照常 / 1 大脑接管行为 / 2 大脑连位置都管
	var bmode := 0
	if brain != null:
		bmode = int(brain.call("mob_tick", self, cdt))
		if state == S.DEAD or not is_inside_tree():
			return
		if bmode == 2:
			rotation.y = _facing
			_yaw_now = _facing
			_tick_flash(dt)
			_drive_anim(_vel.length())
			return
	var lured := _target_valid()
	var pc: Vector3 = (decoy.call("center") as Vector3) if lured else player.center()
	var to := pc - center()
	var dist := to.length() - hit_radius()
	var flat := Vector3(to.x, 0.0, to.z)
	var sdist := 0.0
	var sreach := 0.0
	var in_front := false
	if state == S.CHASE or state == S.WIND or state == S.STRIKE:      # 别的状态用不着
		# 身体表面到对方中心的水平距离：追到多近、扑多远都按它（不然身子长的会把人整个盖住）
		sdist = flat.length() - body_reach(pc)
		# 判中用的：身体表面到对方的距离，带上高度差（只看水平的话，对方在头顶几十米也算「贴身」）
		sreach = Vector2(maxf(sdist, 0.0), maxf(absf(to.y) - _mid, 0.0)).length()
		# 起手用的：水平上已经站到身前（追击就停在这儿，不再往人脚底下钻），高度差还在扑得到的范围里（和原来按中心算的出手距离同一个数）
		in_front = sdist < KEEP_SURF + 0.9 and absf(to.y) < 2.6 * _size + 0.8
	var fdir := flat.normalized() if flat.length_squared() > 0.01 else Vector3.FORWARD
	var p := global_position
	var gy := _ground_lazy(p, dist, dist > 30.0 and not lured)
	var hover := gy + (2.2 if _float else 0.0)
	var cols: Array = def["cols"]

	match (state if bmode == 0 else -1):
		S.IDLE:
			# 刷怪点的怪离点太远（追丢了正往回走）：先回到拴绳六成以内再认人，回去的路上走快一点
			if _rules.is_empty():
				_rules = Turns.tier(lv)
			var homing := anchor.is_finite() and Vector2(p.x - anchor.x, p.z - anchor.z).length() > (LEASH * 2.0 if boss else float(_rules[5])) * 0.6
			_wander_t -= cdt
			if _wander_t <= 0.0:
				_wander_t = randf_range(2.0, 5.0)
				var a := randf() * TAU
				_wander = home + Vector3(cos(a), 0.0, sin(a)) * randf_range(2.0, 9.0)
			var w := _wander - p
			w.y = 0.0
			_vel = w.limit_length(1.0) * _spd * (0.6 if homing else 0.25)
			if w.length() > 0.5:
				_facing = lerp_angle(_facing, atan2(-w.x, -w.z), 1.0 - exp(-4.0 * mdt))
			if not homing and (lured or (dist < (AGGRO * 1.6 if boss else float(_rules[4])) and not player.dun_active)):
				if boss or Turns.may_join(_prey_id(), lv):
					_enter(S.CHASE)
					if not boss:
						_tkey = _prey_id()
						Turns.enter(self, _tkey, 0)
						_cd = maxf(_cd, 0.6)
					Vfx.glint(center() + Vector3.UP * _size, cols[2], 1.0 * _size)
				else:
					# 追的已经够多了：站在原地盯着，等有空位
					_vel = _vel.move_toward(Vector3.ZERO, 20.0 * cdt)
					_facing = lerp_angle(_facing, atan2(-fdir.x, -fdir.z), 1.0 - exp(-5.0 * cdt))
		S.CHASE:
			_facing = lerp_angle(_facing, atan2(-fdir.x, -fdir.z), 1.0 - exp(-8.0 * mdt))
			if roaming:
				home = p
			if not boss:
				if _rules.is_empty():
					_rules = Turns.tier(lv)
				var pk := _prey_id()
				if pk != _tkey:
					_turn = false
					Turns.enter(self, pk, _tkey)
					_tkey = pk
				elif _t < cdt * 1.5:
					Turns.enter(self, pk, 0)      # 被打醒的（没走名额那一关）
			if p.distance_to(home) > (LEASH * 2.0 if boss else float(_rules[5])) or dist > 90.0:
				_enter(S.IDLE)
				Turns.leave(self, _tkey)
				home = p if not anchor.is_finite() else anchor      # 刷怪点的怪：走回点上
				if anchor.is_finite():
					_wander_t = 0.0
			else:
				var keep := 9.0 if _ranged and not boss else 1.6 * _size
				var want := fdir * _spd * clampf((dist - keep) / 2.0, -0.6, 1.0)
				if not _ranged or boss:
					# 近战的：身体表面停在离对方 KEEP_SURF 米的地方（两个条件取近的那个不再往前拱）
					want = fdir * _spd * clampf(minf(dist - keep, sdist - KEEP_SURF) / 2.0, -0.6, 1.0)
				var mine := _my_turn(dist)
				if not mine:
					want = _circle(fdir, dist if _ranged else sdist, cdt)
				_vel = _vel.move_toward(want, 40.0 * cdt)
				if _float:
					hover = clampf(pc.y - 0.9, gy + 1.5, gy + 60.0)
				if boss and _slam_cd <= 0.0 and dist < 9.0:
					_slam_cd = randf_range(7.0, 10.0)
					_enter(S.SLAM, 1.0)
					_slam_pos = Vector3(p.x, gy, p.z)
					_vel = Vector3.ZERO
					Vfx.cast_charge(_slam_pos + Vector3.UP * 0.2, Color(1.0, 0.3, 0.2), 1.0)
					_cry("attack", -3.0)
				elif mine and _cd <= 0.0 and ((_ranged and dist < 26.0) or dist < 2.6 * _size + 0.8 or in_front):
					_enter(S.WIND, (0.55 * float(_rules[6]) if not boss else 0.7) * (Combat.SUP_WIND if Combat.sup_left(self) > 0.0 else 1.0))      # 神识压制：前摇变长
					Vfx.glint(center() + fdir * 0.6 * _size, Color(1.0, 0.9, 0.8), 0.9 * _size)
		S.WIND:
			_vel = _vel.move_toward(-fdir * 1.5, 30.0 * cdt)
			_facing = lerp_angle(_facing, atan2(-fdir.x, -fdir.z), 1.0 - exp(-10.0 * cdt))
			if _t >= _dur:
				_enter(S.STRIKE, 0.4)
				_hit_done = false
				var melee := dist < 4.0 * _size + 1.0
				if _ranged and not melee:
					_fire(5 if boss else 1)
					_hit_done = true
				else:
					# 扑到身体表面离对方 0.8 米为止（以前是中心扑到只剩 1 米：首领整个身子压在人身上）
					_vel = fdir * clampf(minf(dist - 1.0, sdist - 0.8), 0.0, 6.0 * _size) / 0.12
					if _float or lured or player.st != Player.St.GROUND:
						_vel.y = clampf(to.y, -6.0, 8.0) / 0.12
					_cry("attack", -6.0 if not boss else -2.0)
		S.STRIKE:
			if not _hit_done and _t >= 0.12:
				_hit_done = true
				if dist < 2.4 * _size + 0.6 or sreach < 1.7:
					var res := _hit_player(atk * (1.5 if boss else 1.0), boss, to.normalized(), false)
					if res == 2:
						_enter(S.STUN, 1.0)
					elif res == 0 and _turn:
						_yield_turn(float(_rules[3]) + Turns.HIT_REST)      # 刚挨了一下：让人喘口气
			if _t >= 0.12:
				_vel = _vel.move_toward(Vector3.ZERO, 90.0 * cdt)
			if _t >= _dur and state == S.STRIKE:
				_enter(S.RECOVER, 0.7 if not boss else 0.9)
				_cd = randf_range(1.2, 2.2)
		S.SLAM:
			if _t >= _dur:
				Vfx.dun_slam(_slam_pos, cols[2], 1.6)
				if not Vfx.quake(_slam_pos, 5.0):
					Vfx.ground_break(_slam_pos, 1.3, 5.0)
				Sfx.play("slam", -1.0, 0.7)
				player.cam.add_trauma(0.5)
				var d := (pc - Vector3.UP) - _slam_pos
				if Vector2(d.x, d.z).length() < 8.0 and absf(d.y) < 4.0:
					_hit_player(atk * 2.0, true, (d.normalized() + Vector3.UP * 0.6).normalized(), false)
				_enter(S.RECOVER, 1.1)
		S.RECOVER:
			_vel = _vel.move_toward(Vector3.ZERO, 30.0 * cdt)
			if _t >= _dur:
				_enter(S.CHASE)
		S.STUN:
			_vel = _vel.move_toward(Vector3.ZERO, maxf(_vel.length() * 5.0, 8.0) * cdt)
			if _t >= _dur:
				_enter(S.CHASE)
		S.BLOWN:
			_vel.y -= G * cdt
			_vel -= _vel * 0.6 * cdt
			if p.y <= gy + 0.05 and _vel.y < 0.0:
				var spd := _vel.length()
				global_position.y = gy
				if spd > 12.0:
					Vfx.dun_slam(Vector3(p.x, gy, p.z), cols[2], 0.9)
					Vfx.crater(Vector3(p.x, gy, p.z), clampf(spd / 34.0, 0.6, 1.2))
					Sfx.play("slam", -4.0, 0.9)
					player.cam.add_trauma(0.3)
					_vel = Vector3.ZERO
					_take_raw(hp_max * 0.12, Vector3.DOWN, true)
					if state == S.DEAD:
						return
				_enter(S.STUN, 0.7)
			elif _t >= _dur:
				_enter(S.STUN, 0.3)

	var at := global_position
	var at0 := at
	if not Combat.frozen():
		var mv := _vel * mdt
		var sup := Combat.sup_left(self) > 0.0
		if sup:
			mv *= Combat.SUP_MOVE      # 2026-12-01 神识压制（佛掌 R）：走得慢
		var lite := _lean and Vfx.lite and not boss
		var skip := 0
		if lite and state == S.CHASE and not _turn and brain == null and not lured and not sup \
				and dist > (30.0 if _float else 5.0) and _flash <= 0.0 and _punch <= 0.0 and not _body_tilt and _legs.is_empty():
			# 探路一次最多探半米（和挡墙的取样间隔一样），步子大就少跟一帧
			var l1 := _vel.length() * mdt
			skip = 2 if dist > 26.0 and l1 < 0.138 else (1 if l1 < 0.217 else 0)
		if block_fn.is_valid():
			if skip > 0:
				if not _open_to(at, _vel * (mdt * (1.0 + 1.3 * skip))):
					skip = 0      # 前面不通：这一帧老老实实贴着墙走
					mv = _unblocked(mv)
			elif lite and state == S.IDLE:
				# 闲逛是朝一个点直走：一次探到半米外，这一段不再问
				if _lane_c >= mdt and _vel.is_equal_approx(_lane_v):
					_lane_c -= mdt
				else:
					var ahead := clampf(0.49 / maxf(_vel.length(), 0.01), mdt, mdt + 0.3)
					if _open_to(at, _vel * ahead):
						_lane_c = ahead - mdt
						_lane_v = _vel
						_lane_yaw = atan2(-_vel.x, -_vel.z) if _vel.length_squared() > 0.04 else _facing
					else:
						_lane_c = 0.0
						mv = _unblocked(mv)
				if sup:
					_lane_c = 0.0
			elif not (lite and state != S.BLOWN and _open_to(at, mv)):
				mv = _unblocked(mv)
		if skip > 0:
			_gl_left = skip
			_gl_ask = dist < (26.0 if _ranged else 14.0)
			_gl_cap = mdt * 1.3 * skip
			_gl_v = Vector3(_vel.x, 0.0, _vel.z)
			_gl_yaw = atan2(-fdir.x, -fdir.z)
		at += mv
		# 主角离得远（超出身体最长那一头 + PERSONAL）就不用问要不要分开
		var me := player.global_position
		var rx2 := me.x - at.x
		var rz2 := me.z - at.z
		var rmax := maxf(maxf(_half_x, _half_z) + _body_off.length(), 0.3) + PERSONAL + 0.01
		if rx2 * rx2 + rz2 * rz2 < rmax * rmax:
			global_position = at
			_keep_apart(cdt, mv)
			at = global_position
			at0 = at
	if state != S.BLOWN:
		# 贴地 / 悬浮高度
		if state == S.STRIKE and not _float:
			_vel.y -= G * cdt
			at.y = maxf(at.y, gy)
		elif absf(hover - at.y) > 0.0005:
			at.y = lerpf(at.y, hover, 1.0 - exp(-8.0 * cdt))
		if at.y < gy:
			# 往下扑（主角在脚下 / 倒在地上）的余势别把身子带进地里：以前收招那零点几秒会沉下去大半米
			at.y = gy
			_vel.y = maxf(_vel.y, 0.0)
	if at != at0:
		global_position = at      # 位置一帧只写一次：每写一次，整副模型的变换都要重推
	if _facing != _yaw_now:
		_yaw_now = _facing
		rotation.y = _facing

	# 简单的肢体摆动：走动时腿前后摆，蓄势时下沉，浮空的上下浮动
	var spd_now := _vel.length()
	_phase += cdt * (4.0 + spd_now * 1.2)
	if not _legs.is_empty():
		var sw := sin(_phase) * clampf(spd_now / maxf(_spd, 1.0), 0.0, 1.0)
		for i in _legs.size():
			if _float:
				_legs[i].rotation.z = sin(_phase * 2.0) * 0.6 * (1.0 if i == 0 else -1.0)   # 扇翅
			else:
				_legs[i].rotation.x = sw * (0.7 if i % 2 == 0 else -0.7)
	var squash := 0.0
	if state == S.WIND or state == S.SLAM:
		squash = clampf(_t / maxf(_dur, 0.01), 0.0, 1.0) * (0.22 if _anim == null else 0.08)
	# 身子就是原样、上一帧也是原样：不重写
	var busy := squash > 0.0 or _punch > 0.0 or (_float and not _unseen)
	if busy or _body_busy or _size != _size_now:
		_body_busy = busy
		_size_now = _size
		_body.scale = Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5) * _size
		_body.position = Vector3(0.0, sin(_phase * 0.5) * 0.12 if _float else 0.0, 0.0)
		_apply_punch(cdt)
	if state == S.BLOWN:
		_body.rotation.x += 9.0 * cdt
		_body_tilt = true
	elif state == S.STRIKE:
		_body.rotation.x = lerp_angle(_body.rotation.x, -0.35 if _anim == null else -0.1, 1.0 - exp(-12.0 * cdt))
		_body_tilt = true
	elif _body_tilt:
		var tilt := lerp_angle(_body.rotation.x, 0.0, 1.0 - exp(-12.0 * cdt))
		if absf(angle_difference(tilt, 0.0)) < 0.0005:
			tilt = 0.0
			_body_tilt = false
		_body.rotation.x = tilt
	_tick_flash(dt)
	_drive_anim(spd_now)
