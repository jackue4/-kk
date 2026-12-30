extends Node3D
## boss_kit：巨型 Boss 本体的基类（2026-12-09 从涩谷「晶渊巨像」cb_boss.gd 抽出来；怎么做新 Boss 见 _tasks/boss_kit/README.md）。
## 子类 `extends "res://scripts/boss_kit/bk_boss.gd"`，在 _init() 里填配置（名字 / 模型 / 动画编号 / 血量 / 阶段 / 调色板），
## 在 _build() 里挂骨骼点和可打部位，再写招式 `_a_<招名>()` 和出招权重 `_weights()`。基类管：
## · 模型（生物资源库 Models.place）放大到 height 米、动画手动推进（Combat.cdt：顿帧时一起停）、受击闪光叠加层；
## · 状态机 DORMANT → RISE → IDLE / MOVE ⇄ ATTACK → SHIFT（转阶段）/ DOWN（破绽）/ ULT（大招）→ DYING → DEAD；
## · 出招时间线：_at(秒, 回调) / _begin(招名, 冷却) / _end_at(秒) / _cancel()（被打断：没放出去的全取消、预警收掉）/ _live(预警节点)；
## · 想下一招：离远了走过去，喘口气（gap）后按 _weights() 的权重抽一招（不连放同一招、冷却中的不放）；
## · 挨打：部位 → part_hit（无敌 / 部位自己的血 / 倍率 / 同一下打中几处只算最重 / 阶段血线锁血 → 转阶段 / 死）；
## · 身体：转向、贴地（着地的脚按到地面）、拆场景（bk_wreck：身子撞楼 / 手扫进楼）、把主角推出身体、活动范围；
## · 打主角统一走 director.hit_player(info, 来源点)：同一个 tag 只中一次（_hit）。
## 所有特效挂在 BkFx.root 下（调色板 fx_palette），Boss 删掉，特效跟着一起没。
## 故意不写 class_name：const BkBoss := preload("res://scripts/boss_kit/bk_boss.gd")。

const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")
const BkPart := preload("res://scripts/boss_kit/bk_part.gd")
const BkWreck := preload("res://scripts/boss_kit/bk_wreck.gd")
const Models := preload("res://scripts/creature_model.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const ComicSfx := preload("res://scripts/comic_sfx.gd")
const ComicHit := preload("res://scripts/comic_hit.gd")
const CS := preload("res://scripts/combat_stats.gd")
const OVERLAY := preload("res://shaders/boss_kit/bk_overlay.gdshader")
const BkHit := preload("res://scripts/boss_kit/bk_hit.gd")
const Crit := preload("res://scripts/crit.gd")      # 2026-12-14 通用暴击

enum S { DORMANT, RISE, IDLE, MOVE, ATTACK, SHIFT, DOWN, ULT, DYING, DEAD }

signal phase_changed(p: int)
signal died
signal part_broken(part: String)
signal ult_state(on: bool)
signal downed(sec: float)        # sec < 0：只是砸完卡住的空门（不算破绽，核心不加倍）
## 2026-12-10 联机（bk_net.gd 接）：镜像上本机主角打出的伤害 → 发给权威；权威这边出招 / 碎部位 / 转阶段 / 收大招 / 倒下 → 广播
signal net_hit(part: String, eff: float, raw: float)
signal net_event(kind: String, data: Array)

# ==================== 子类在 _init() 里填的配置 ====================
var boss_name := "Boss"
var snd_roar := "boss_cg_roar"      # 转阶段 / 登场的咆哮、走路、击败（子类换成自己的；2026-12-15）
var snd_step := "boss_cg_step"
var snd_die := "boss_cg_die"
var snd_ult := "boss_cg_ult_loop"      # 大招蓄着的时候一直响
var boss_title := ""
var eng_tag := "BOSS"                    # HUD 登场题名下面的英文小字
var model_id := ""                       # 生物资源库的模型名（creature_model.gd 认的）
var height := 30.0                       # 放大到多高（米）
var hp_base := 30000.0                   # 元婴的血量（× CS.boss_k 换到各境界）
var phase_at: Array[float] = [0.65, 0.30]            # 血线：到这里锁血 → 转下一阶段
var phase_names: Array[String] = ["一阶", "二阶", "三阶"]
var speed: Array[float] = [0.72, 0.8, 0.95]          # 各阶段动画速度（巨物要慢）
var gap: Array[float] = [1.5, 1.15, 0.7]             # 各阶段两招之间喘口气的秒数
var turn: Array[float] = [0.55, 0.7, 0.95]           # 各阶段转身速度（弧度 / 秒）
var move_spd := 7.5                      # 走路速度（米 / 秒，× 动画速度）
var roam := 150.0                        # 离 home 最多这么远
var approach := 46.0                     # 主角比这远就走过去
var push_r := 0.9                        # 把主角推出身体的半径（× s）
var push_h := 2.55                       # 身体多高（× s）以内推
var body_r := 0.95                       # 拆场景：身子外沿半径（× s）
var anim := {"idle": "", "walk": "", "hurt": "", "down": "", "roar": ""}   # 动画编号（资源库动画名的最后一段）
var walk_cycle := 1.67                   # 走路动画一个循环的秒数（每半个循环踩一步）
var down_fall := 1.3                     # 倒地动画里身子砸到地上的时刻（秒）
var down_len := 2.33                     # 倒地动画总长（倒放 = 爬起来）
var feet: Array[String] = []             # 贴地 / 踩步用的脚骨（一般两只）
var hand_keys: Array[String] = ["hand_l", "hand_r"]   # 出招时扫进楼里会拆的挂点（_build 里 _off 过的）
var pip_parts: Array[String] = []        # HUD 上画成记号的弱点部位（碎了变空心）
var col_main := Color(1.0, 0.22, 0.72)
var col_alt := Color(0.58, 0.28, 1.0)
var fx_palette := {}                     # BkFx 调色板（空 = 默认品红紫）
var veins_shader: Shader = null          # 可选：身上的发光纹路叠加层（转阶段 / 濒死时亮起来）

# ==================== 运行时 ====================
var director: Node = null
var player: Player = null                # 本机主角：打不打得中、推出身体、镜头震动都只判它
## 2026-12-10 联机：target = 瞄准 / 面朝 / 追谁（单机 = 主角；联机 = 权威挑的那个人，可能是别人的木偶，见 tgt()）。
## puppet = 镜像：权威在别人那边算，这份不自己想招、不自己转阶段 / 碎部位 / 死，按 bk_net 转来的消息照做（打在它身上照样出数字、
## 先在本地扣一点血好看，但碎不碎、转不转、死不死以权威为准）；net_pos 是权威那份的位置（镜像平滑跟过去）
var target: Node3D = null
var target_id := 0
var puppet := false
# SDK 的巨像只由服务端采样，旧联机的傀儡仍有本机算伤路径，不能共用该开关。
var room_mirror := false
var net_pos := Vector3.INF
var net_yaw := 0.0
var my_dmg := 0.0                        # 本机主角打出的伤害（打赢后分遗藏看它）
var _net_go := false                     # 镜像：bk_net 正在照消息执行（只有这时 attack 放行）
var _net_v := 0.0                        # 镜像：权威那份的走路速度（切走 / 停的动画）
var level: Node = null
var mobile := false
var home := Vector3.ZERO

var hp := 1.0
var max_hp := 1.0
var phase := 0
var state := S.DORMANT
var atk := ""
var s := 11.0                            # 模型放大倍数：模型自己的 1 米 = 世界 s 米
var hover := 0.0
var ult_left := -1.0
var ult_done := false
var down_left := 0.0
var dmg_taken := 0.0
var stat := {"hits": 0, "blocked": 0}    # 自检：每招放了几次、打中主角几次
var parts := {}
# 直接用脚本常量作初值会让工具版额外持有它，按涩谷预读顺序退出时出现资源残留。
# 实例初始化时取同一份预载脚本，保留子类覆盖入口，不在战斗中重新加载。
var wreck_script: Script = _default_wreck_script()
var wreck: Node = null

var _m: Node3D
var _anim: AnimationPlayer
var _sk: Skeleton3D
var _meshes: Array = []
var _clips := {}
var _offs := {}
var _feet_i: Array[int] = []
var _t := 0.0
var _state_t := 0.0
var _jobs: Array = []
var _live_fx: Array = []
var _cd := {}
var _last_atk := ""
var _gap := 2.5
var _n := 0
var _hit_tags := {}
var _ov: ShaderMaterial
var _veins: ShaderMaterial = null
var _flash := 0.0           # 挨打时轮廓边亮多少（_crk 平滑过的；2026-12-16 起不再整身闪白）
var _crk: BkHit = BkHit.new()
var hit_tone := Color(1.0, 0.68, 0.22)      # 裂纹的光（子类按身子的底色挑个对得上的）
var _took: Array = []       # 正在结算的这一下：[部位, 谁打的, 重不重]
var _lean := Vector2.ZERO   # 挨了重的往后微微一仰（世界 xz，弧度），脚底不动
var _lean_v := Vector2.ZERO
var _lean_t := 9.0
var _lean_m0 := Transform3D.IDENTITY
var _lean_on := false
var _crit := false       # 2026-12-14 正在结算的这一下是不是暴击（part_hit 掷、_flash_part 飘字时读）
var _veins_k := 0.0
var _veins_goal := 0.0
var _step_t := 0.0
var _step_foot := 0
var _trample_t := 0.0
var _move_t := 0.0
var _yaw := 0.0
var _yaw_goal := 0.0
var _turn := 0.5
var _hover_goal := 0.0
var _hover_rate := 10.0
var _dd := {}
var _dd_frame := -1
var _wreck_t := 0.0
var _sole_h := 0.0                       # 脚骨离脚底多高（模型单位；几只脚里最小的那个，自检读它）
var _sole_hs: Array[float] = []          # 每只脚各自的「脚骨离脚底」（模型单位，按蒙皮顶点量的，见 _calib_feet）
var _plant := 0.0                        # 贴地修正（米）
var _loop := ""
var _rise_k := 1.0
var _cur_clip := ""


func _default_wreck_script() -> Script:
	return BkWreck


# ====================================================================
# 子类可以覆盖的钩子（默认实现能跑）
# ====================================================================

## 挂骨骼点（_off）和可打部位（add_part）。模型已经放好、s 已经算好
func _build() -> void:
	pass


## 这一阶段、主角在 d 米外 / 比 Boss 脚底高 alt 米时，各招的权重 {招名: 权重}
func _weights(_d: float, _alt: float) -> Dictionary:
	return {}


## 全部招式名（自检逐个放）
func moves() -> Array[String]:
	return []


## 出招中每帧（比如一边放一边转向主角）
func _tick_attack(_dt: float) -> void:
	pass


## 转到第 to 阶段之后：默认 2.8 秒后接着打
func _on_shift(_to: int) -> void:
	_at(2.8, func() -> void:
		state = S.IDLE
		_gap = 0.6)


## 有自己血的部位被打碎了（弱点 → 破绽、召唤物 → 少一个……）
func _on_part_broken(_p: BkPart) -> void:
	pass


## 大招：开始 / 每帧 / 收尾（state = ULT 时 _tick_ult 每帧调；ult_left 给 HUD 倒计时）
func _ult_begin() -> void:
	ult_done = true
	state = S.IDLE


func _tick_ult(dt: float) -> void:
	Sfx.loop("boss_ult", snd_ult, 1.0, 1.0, 0.8)
	ult_left -= dt
	if ult_left <= 0.0:
		if puppet:
			ult_left = 0.0
			return      # 镜像：时间到了也等权威说收（不然这边先炸、那边界钉刚碎完）
		net_event.emit("ue", [])
		_ult_end(false)


func _ult_end(_cleared: bool) -> void:
	ult_left = -1.0
	ult_state.emit(false)
	state = S.IDLE


## 倒地时身子砸到地上那一下（back = 背着地的那一点，已贴地）
func _on_fall(back: Vector3) -> void:
	_impact_fx(back, 0.9 * s, 0.9, "")
	_blast(back + Vector3.UP * 3.0, 12.0, 3.0, Vector3.DOWN, false)


## 击败的最后一下（倒地 3.6 秒后）：默认身子消失 + 一大圈碎块
func _on_shatter(c: Vector3) -> void:
	# 2026-12-15 死亡都换成彩色闪烁 + 电子分解（Vfx.glitch_death 拍替身）；没放成才撒老的碎块
	if not Vfx.glitch_death(_m, {"big": true, "dur": 1.2}):
		BkFx.shards(c, 4.0, 16 if mobile else 36, 1.4)
	_m.visible = false
	BkFx.boom(c, 26.0)
	ComicSfx.pop(c + Vector3.UP * 4.0, "DEFEAT!", {"size": 1.8, "tilt": -0.06})
	Sfx.play(snd_die, 3.0)
	_cam(c, 0.9)


## 踩一步（fp = 落脚点，已贴地）：碎块 + 小波动 + 震 + 踩塌脚下的楼
func _on_step(fp: Vector3) -> void:
	BkFx.shards(fp, 1.0, 2 if mobile else 4, 0.6)
	Vfx.space_ring(fp + Vector3.UP * 0.5, 0.35 * s, Color(0.9, 0.85, 1.0), 0.4, 0.03)
	_cam(fp, 0.22)
	Sfx.play_at(snd_step, fp, 0.0, 1.0, 45.0, 320.0)
	_blast(fp + Vector3.UP * 4.0, 0.5 * s, 1.4, _fwd(), true)


## HUD 读的状态（bk_hud.gd）：阶段、弱点记号、倒计时、倒计时旁边的小签
func hud_info() -> Dictionary:
	return {"phase": phase, "phase_name": phase_names[mini(phase, phase_names.size() - 1)], "pips": pip_parts.size(), "pips_left": pips_left(),
		"countdown": ult_left if state == S.ULT else -1.0, "counter": ""}


## HUD 的大字播报：ev = intro / phase / part / ult / down / gap / won / lost / flee；返回 [大字, 颜色, 副字, 印章字]（空数组 = 不播）
func hud_text(ev: String, arg: Variant = null) -> Array:
	match ev:
		"intro":
			return [boss_name, col_main, boss_title, "王"]
		"phase":
			return [phase_names[clampi(int(arg), 0, phase_names.size() - 1)], col_main if int(arg) < 2 else Color(1.0, 0.86, 0.2), "", ""]
		"down":
			return ["破绽", Color(0.75, 1.0, 0.3), "核心伤害提升", "破"]
		"gap":
			return ["空门", Color(0.75, 1.0, 0.3), "", ""]
		"won":
			return ["%s　击破" % boss_name, Color(1.0, 0.86, 0.2), "", "胜"]
		"lost":
			return ["败退", col_main, "片刻后重整", ""]
		"flee":
			return ["脱离战斗", Color.WHITE, "", ""]
	return []


# ====================================================================
# 搭建
# ====================================================================

func _ready() -> void:
	BkFx.setup(self, fx_palette, mobile)
	var r := _body(self)
	if r.is_empty():
		push_error("bk_boss: 没有模型 " + model_id)
		return
	var box: AABB = r["aabb"]
	_ov = ShaderMaterial.new()
	_ov.shader = OVERLAY
	_ov.set_shader_parameter("tint", col_main)
	_ov.set_shader_parameter("rim", 0.55)
	_ov.set_shader_parameter("bh_col", hit_tone)
	if veins_shader != null:
		_veins = ShaderMaterial.new()
		_veins.shader = veins_shader
		_ov.next_pass = _veins
	for mi: MeshInstance3D in _meshes:
		mi.material_overlay = _ov
		mi.extra_cull_margin = height * 1.2
	wreck = wreck_script.new()
	wreck.name = "Wreck"
	wreck.set("level", level)
	wreck.set("mobile", mobile)
	add_child(wreck)
	_feet(box)
	_calib_feet()
	_build()
	visible = false
	set_physics_process(false)


## 摆模型：挂到 on 下面，按身高放大，认骨架和动画。返回 creature_model.gd 的那份（没有模型是空的）
func _body(on: Node3D) -> Dictionary:
	_m = Node3D.new()
	_m.name = "Model"
	on.add_child(_m)
	var r := Models.place(model_id, _m, not mobile)
	if r.is_empty():
		return r
	_anim = r["anim"]
	var box: AABB = r["aabb"]
	s = height / maxf(box.size.y, 0.5)
	_m.scale = Vector3.ONE * s
	_m.position.y = -box.position.y * s
	_m.set_meta("base_y", _m.position.y)
	_m.set_meta("box_y", _m.position.y)
	_sk = ((r["root"] as Node).find_children("*", "Skeleton3D", true, false)[0]) as Skeleton3D
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for n: String in _anim.get_animation_list():
			_clips[n.get_slice("_", n.get_slice_count("_") - 1)] = n
	_meshes = r["meshes"]
	return r


## 脚底高度：之后每帧按它把着地的那只脚按到地面（_tick_plant）
func _feet(box: AABB) -> void:
	var inv := _m.global_transform.affine_inverse() * _sk.global_transform
	var lo := INF
	for bn: String in feet:
		var bi := _sk.find_bone(bn)
		if bi >= 0:
			_feet_i.append(bi)
			lo = minf(lo, (inv * _sk.get_bone_global_rest(bi).origin).y)
	_sole_h = (lo - box.position.y) if lo < INF else 0.0
	for i in _feet_i.size():
		_sole_hs.append(_sole_h)


## PF-184：脚底标定要等显卡把顶点读回来，开打那一帧停二三十毫秒。Windows 原生客户端在城里的黑幕下拿一只不进场的先量好存着
## （cb_director._prewarm_entry 调，holder = 临时挂模型的节点），真开打时直接取。存的是模型自己的尺寸，和站在哪无关
func calib_ahead(holder: Node3D) -> void:
	calib_cache_on = true
	var r := _body(holder)
	_m.visible = false
	if not r.is_empty():
		_feet(r["aabb"])
		_calib_feet()
	_m.queue_free()


## 挂一个骨骼点：key 跟着 bone 走，skel_off = 待机姿势里相对骨骼的偏移（骨架空间，模型单位）
func _off(key: String, bone: String, skel_off: Vector3) -> void:
	var i := _sk.find_bone(bone)
	if i < 0:
		push_warning("bk_boss: 没有骨骼 " + bone)
		i = 0
	var rest := _sk.get_bone_global_rest(i)
	_offs[key] = [i, rest.basis.inverse() * skel_off]


## 骨骼挂点的世界坐标
func pt(key: String) -> Vector3:
	if not _offs.has(key):
		return global_position
	var o: Array = _offs[key]
	var pose := _sk.get_bone_global_pose(int(o[0]))
	return _sk.global_transform * (pose.origin + pose.basis * (o[1] as Vector3))


## 挂一个可打部位（名字要先 _off 过）：r_k = 半径（× s）、mult = 伤害倍率、own_k > 0 = 有自己的血（Boss 总血 × own_k，打空了碎）
func add_part(nm: String, r_k: float, mult: float, own_k := 0.0, shown := "") -> BkPart:
	var p := BkPart.new()
	p.host = self
	p.part = nm
	p.display_name = shown if shown != "" else boss_name
	p.body_r = r_k * s
	p.mult = mult
	p.chips = [col_main.lightened(0.12), col_alt, Color(1.0, 0.92, 0.98), Color(0.16, 0.05, 0.24)]
	p.name = "Part_" + nm
	p.top_level = true
	add_child(p)
	parts[nm] = p
	if room_mirror and not is_in_group("room_boss"):
		add_to_group("room_boss")      # 联机木偶，出手走位从这里找部位（main._room_pick）
	if own_k > 0.0:
		p.set_meta("own_k", own_k)
	return p


## 开打前定血量（导演按主角境界给）
func setup_hp(realm: int) -> void:
	max_hp = hp_base * CS.boss_k(realm)
	hp = max_hp
	for p: BkPart in parts.values():
		if p.has_meta("own_k"):
			p.own_max = max_hp * float(p.get_meta("own_k"))
			p.own_hp = p.own_max
			p.broken = false


# ====================================================================
# 对外
# ====================================================================

func alive() -> bool:
	return state != S.DORMANT and state != S.DYING and state != S.DEAD and visible


func hp_ratio() -> float:
	return clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)


func invuln() -> bool:
	return state == S.RISE or state == S.SHIFT


func phase_title() -> String:
	return phase_names[mini(phase, phase_names.size() - 1)]


func pips_left() -> int:
	var n := 0
	for k: String in pip_parts:
		if parts.has(k) and not (parts[k] as BkPart).broken:
			n += 1
	return n


## 镜头 / 自动转向瞄的点：胸口和核心之间（倒地时是核心）；没挂这两个点就取身高六成
func aim_point() -> Vector3:
	if not _offs.has("body"):
		return global_position + Vector3.UP * height * 0.6
	if state == S.DOWN and _offs.has("core"):
		return pt("core")
	return pt("body").lerp(pt("core"), 0.35) if _offs.has("core") else pt("body")


## 循环世界整体挪了 off：身子、活动范围中心、特效根、拆场景队列一起挪（子类有别的世界坐标的东西再补）
func shift_world(off: Vector3) -> void:
	global_position += off
	home += off
	if BkFx.root != null and is_instance_valid(BkFx.root):
		BkFx.root.global_position += off
	if wreck != null:
		wreck.call("shift", off)


## 从地底升起（导演的登场演出调）
func rise(at: Vector3) -> void:
	home = Vector3(at.x, 0.0, at.z)
	global_position = Vector3(at.x, _gy(at.x, at.z), at.z)
	visible = true
	set_physics_process(true)
	state = S.RISE
	_state_t = 0.0
	_rise_k = 0.0
	phase = 0
	hover = 0.0
	_hover_goal = 0.0
	_veins_k = 0.0
	_veins_goal = 0.0
	ult_done = false
	_face_player(true)
	_play(str(anim["roar"]), 0.7)
	_loop = str(anim["roar"])
	_plant = 0.0
	_m.position.y = -height * 1.05 + _m_base()


## 联机中途加入：升起动画直接到头（导演 net_start 调，紧跟 rise）
func finish_rise() -> void:
	_rise_k = 1.0
	_m.position.y = _m_base()
	_loop = str(anim["idle"])
	_loop_play(str(anim["idle"]), 1.0, 0.1)


func _m_base() -> float:
	return float(_m.get_meta("base_y", 0.0))


## 脚底标定：按蒙皮把顶点算出来（待机姿势第一帧），每只脚取「主要挂在这只脚骨或它的子骨（脚趾）上的顶点」的最低点当脚底，
## 再把模型放到「最低的脚底踩在本体原点」的高度。
## 12-09 晚负责人：「boss 还是没有站到地面上，还是浮空的」—— 原来脚底按模型包围盒的底算，包围盒是 creature_model 缓存时
## 随手那个姿势烘出来的，晶石巨像的包围盒底比真脚底低 0.7 个模型单位（放大后 6 米）：模型被整体抬高 6 米，
## 贴地又拿同一个错的脚底去对，自检也拿它去量，所以一直报「站在地上」。现在自检 ground 模式直接量蒙皮网格的最低点。
## PF-51b：脚底标定计时。calib_log 每次一条 {"ms", "first", "cached"}；first = 本进程里第一次标定（首次开打），之后都算「退场后再开打」。
## 有界缓存开关默认关：实测游玩中超过 4 ms 才由主控决定打开（任务卡 PF-51b 实现要点 3）。开了以后同模型 / 档位 / 脚骨 / 待机动画直接取上次结果，
## 输出（_sole_hs、_sole_h、模型抬高）与现标定逐值相同；最多存 CALIB_CACHE_MAX 份。
const CALIB_CACHE_MAX := 4
static var calib_cache_on := false
static var calib_log: Array[Dictionary] = []
static var _calib_cache: Dictionary = {}


func _calib_feet() -> void:
	var t0 := Time.get_ticks_usec()
	var first := calib_log.is_empty()
	var key := "%s|%s|%s|%s" % [model_id, mobile, ",".join(PackedStringArray(feet)), str(anim.get("idle", ""))]
	var cached := false
	_idle_pose()
	if calib_cache_on and _calib_cache.has(key) and _sk != null and not _feet_i.is_empty():
		var hit: Dictionary = _calib_cache[key]
		var hs: Array[float] = []
		hs.assign(hit["hs"])
		_sole_hs = hs
		_sole_h = float(hit["h"])
		_m.position.y = -float(hit["low"]) * s
		_m.set_meta("base_y", _m.position.y)
		cached = true
	else:
		var low := _calib_feet_run()
		if calib_cache_on and low < INF:
			if _calib_cache.size() >= CALIB_CACHE_MAX:
				_calib_cache.erase(_calib_cache.keys()[0])
			_calib_cache[key] = {"hs": _sole_hs.duplicate(), "h": _sole_h, "low": low}
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	calib_log.append({"ms": ms, "first": first, "cached": cached})
	print("[boss] %s 脚底标定计时 %.2f ms · %s%s" % [boss_name, ms, "首次开打" if first else "再开打", " · 缓存命中" if cached else ""])


## 摆成待机第一帧。取缓存的时候也要摆：开场镜头和血条是按这个姿势找部位的
func _idle_pose() -> void:
	if _feet_i.is_empty() or _sk == null:
		return
	if _anim != null and _clips.has(str(anim.get("idle", ""))):
		_anim.play(str(_clips[str(anim["idle"])]), 0.0)
		_anim.seek(0.0, true)
		_anim.advance(0.0)
	_sk.force_update_all_bone_transforms()


## 原标定本体（PF-51b 只抽成函数、返回模型空间脚底最低点，算法不变；没标出来返回 INF）
func _calib_feet_run() -> float:
	if _feet_i.is_empty() or _sk == null:
		return INF
	# 骨骼 → 第几只脚（脚骨和它所有的子骨）
	var foot_of := {}
	for fi in _feet_i.size():
		var stack: Array[int] = [_feet_i[fi]]
		while not stack.is_empty():
			var b: int = stack.pop_back()
			foot_of[b] = fi
			for cb: int in _sk.get_bone_children(b):
				stack.append(cb)
	var inv := _m.global_transform.affine_inverse() * _sk.global_transform    # 骨架空间 → 模型空间（没乘缩放）
	var sole: Array[float] = []
	for fi in _feet_i.size():
		sole.append(INF)
	for mi: MeshInstance3D in _meshes:
		var skin := mi.skin
		if mi.mesh == null or skin == null:
			continue
		var xf: Array[Transform3D] = []
		var bone_of: Array[int] = []
		for j in skin.get_bind_count():
			var bi := skin.get_bind_bone(j)
			if bi < 0:
				bi = _sk.find_bone(skin.get_bind_name(j))
			bone_of.append(bi)
			xf.append(inv * _sk.get_bone_global_pose(maxi(bi, 0)) * skin.get_bind_pose(j))
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bn: Variant = arr[Mesh.ARRAY_BONES]
			var wt: Variant = arr[Mesh.ARRAY_WEIGHTS]
			if bn == null or wt == null or vs.is_empty():
				continue
			var w_arr := wt as PackedFloat32Array
			var nb := w_arr.size() / vs.size()
			if nb <= 0:
				continue
			for vi in vs.size():
				var best := -1.0
				var bj := -1
				var p := Vector3.ZERO
				for k in nb:
					var ww: float = w_arr[vi * nb + k]
					if ww <= 0.0:
						continue
					var j := int(bn[vi * nb + k])
					if j >= xf.size():
						continue
					p += (xf[j] * vs[vi]) * ww
					if ww > best:
						best = ww
						bj = j
				if bj < 0 or not foot_of.has(bone_of[bj]):
					continue
				var fi: int = foot_of[bone_of[bj]]
				sole[fi] = minf(sole[fi], p.y)
	var low := INF
	for fi in _feet_i.size():
		if sole[fi] == INF:
			continue
		var fy := (inv * _sk.get_bone_global_pose(_feet_i[fi])).origin.y
		_sole_hs[fi] = fy - sole[fi]
		low = minf(low, sole[fi])
	if low == INF:
		push_warning("bk_boss: 脚上没找到蒙皮顶点，脚底按包围盒算（可能浮空）")
		return INF
	_sole_h = _sole_hs.min()
	_m.position.y = -low * s
	_m.set_meta("base_y", _m.position.y)
	print("[boss] %s 脚底标定：脚骨离脚底 %s 模型单位 · 模型抬高 %.2f 米（包围盒算的是 %.2f 米）" % [boss_name, str(_sole_hs), _m.position.y, float(_m.get_meta("box_y", 0.0))])
	return low


## 出一招（自检也直接调）：招名 nm → 子类的 _a_<nm>()；"ult" → _ult_begin()
func attack(nm: String) -> void:
	if puppet and not _net_go:
		return       # 镜像不自己出招（转阶段后自动接大招之类），等权威的消息
	if not puppet:
		net_event.emit("a", [nm])
	if nm == "ult":
		_cancel()
		state = S.ULT
		_ult_begin()
		return
	var fn := "_a_" + nm
	if has_method(fn):
		call(fn)
	else:
		push_warning("bk_boss: 没有招式 " + fn)


# ====================================================================
# 每帧
# ====================================================================

func _process(delta: float) -> void:
	if room_mirror:
		return
	if state == S.DORMANT or state == S.DEAD:
		return
	var dt := Combat.cdt(delta)
	_t += dt
	_state_t += dt
	_run_jobs()
	_tick_anim(dt)
	match state:
		S.RISE:
			_tick_rise(dt)
		S.IDLE, S.MOVE:
			if puppet:
				_tick_mirror(dt)
			else:
				_tick_brain(dt)
		S.ATTACK:
			_tick_attack(dt)
		S.DOWN:
			down_left -= dt
		S.ULT:
			_tick_ult(dt)
	if _lean_on:
		_m.transform = _lean_m0      # 上一帧仰的先还回去：底下有的 Boss 每帧重写整个变换，有的只写高度
		_lean_on = false
	_tick_body(dt)
	_tick_lean(dt)
	_place_parts()
	_crk.tick(maxf(dt, delta * 0.7), _hit_mats())      # 顿帧的时候裂纹照样铺开：那一下正是要看它的时候
	_flash = _crk.glow
	_ov.set_shader_parameter("flash", _flash)
	if _veins != null:
		_veins_k = move_toward(_veins_k, _veins_goal, dt * 0.6)
		_veins.set_shader_parameter("k", _veins_k)
		_veins.set_shader_parameter("t", _t)
	if _hit_tags.size() > 64:
		for k: String in _hit_tags.keys():
			if _t - float(_hit_tags[k]) > 12.0:
				_hit_tags.erase(k)


func _run_jobs() -> void:
	var i := 0
	while i < _jobs.size():
		var j: Array = _jobs[i]
		if _t >= float(j[0]):
			_jobs.remove_at(i)
			(j[1] as Callable).call()
			continue
		i += 1


## delay 秒后（Boss 自己的战斗时钟）调 fn
func _at(delay: float, fn: Callable) -> void:
	_jobs.append([_t + delay, fn])


func _tick_anim(dt: float) -> void:
	if _anim == null:
		return
	_anim.advance(dt)
	if _loop != "" and _cur_clip == _loop and not _anim.is_playing():
		_anim.play(str(_clips.get(_loop, "")), 0.15, _anim.get_playing_speed() if _anim.get_playing_speed() != 0.0 else 1.0)


func _play(id: String, spd := 1.0, blend := 0.22, from := 0.0) -> void:
	if _anim == null or not _clips.has(id):
		return
	_loop = ""
	_cur_clip = id
	_anim.play(str(_clips[id]), blend, spd)
	if from > 0.0:
		_anim.seek(from, true)


func _play_back(id: String, spd := 1.0) -> void:
	if _anim == null or not _clips.has(id):
		return
	_loop = ""
	_cur_clip = id
	_anim.play(str(_clips[id]), 0.1, -spd, true)


## 定格在某个动画的某一刻
func _hold(id: String, at: float) -> void:
	if _anim == null or not _clips.has(id):
		return
	_loop = ""
	_cur_clip = id
	_anim.play(str(_clips[id]), 0.0, 0.0)
	_anim.seek(at, true)


## 播一段并循环（待机 / 走 / 举手）
func _loop_play(id: String, spd := 1.0, blend := 0.22) -> void:
	_play(id, spd, blend)
	_loop = id


## 贴地：站着 / 走 / 出招时，着地的那只脚（几只里最低的）的脚底按到地面上；倒地 / 跳起来 / 升起时不管
func _tick_plant(g: float, dt: float) -> void:
	if _feet_i.is_empty() or state == S.RISE or state == S.DOWN or state == S.DYING or state == S.DEAD or hover > 0.5:
		return
	var lo := INF
	for i in _feet_i.size():
		lo = minf(lo, (_sk.global_transform * _sk.get_bone_global_pose(_feet_i[i]).origin).y - _sole_hs[i] * s)
	if lo == INF:
		return
	var sole := lo
	var want := clampf(_plant + (g + hover - sole), -0.3 * s, 0.3 * s)
	_plant = lerpf(_plant, want, 1.0 - exp(-10.0 * dt))
	_m.position.y = _m_base() + _plant


## 拆场景：身子外沿撞到的楼挖掉（走路 / 转身 / 跳落都算）；出招时两只手扫过 / 砸进楼里也挖
func _tick_wreck(dt: float) -> void:
	_wreck_t -= dt
	if _wreck_t > 0.0 or wreck == null or state == S.RISE or state == S.DYING or state == S.DEAD:
		return
	_wreck_t = 0.12
	wreck.call("body", global_position, body_r * s, height, _fwd())
	if state == S.ATTACK or state == S.SHIFT or state == S.ULT or state == S.DOWN:
		for k: String in hand_keys:
			if not _offs.has(k):
				continue
			var hp_ := pt(k)
			if bool(wreck.call("inside", hp_)):
				wreck.call("hit", hp_, 6.5, 2.6, _flat(hp_ - global_position), false, false)


func _tick_rise(dt: float) -> void:
	_rise_k = minf(_rise_k + dt / 2.6, 1.0)
	var e := 1.0 - pow(1.0 - _rise_k, 3.0)
	_m.position.y = lerpf(-height * 1.05, 0.0, e) + _m_base()
	_step_t -= dt
	if _step_t <= 0.0 and _rise_k < 1.0:
		_step_t = 0.18
		var a := randf() * TAU
		var p := global_position + Vector3(cos(a), 0.0, sin(a)) * s * randf_range(0.6, 1.2)
		BkFx.shards(p, 1.4, 3 if mobile else 5)
		_cam(p, 0.18)


## 身体：转向、悬空高度、贴地、拆场景、活动范围（子类的追踪类招式在 _tick_attack 里挪身子）
func _tick_body(dt: float) -> void:
	if puppet and net_pos.is_finite() and state != S.RISE and state != S.DYING and state != S.DEAD:
		var dx := net_pos.x - global_position.x
		var dz := net_pos.z - global_position.z
		if dx * dx + dz * dz > 900.0:
			global_position.x = net_pos.x       # 差太远（刚加入 / 卡了一阵）：直接跳过去
			global_position.z = net_pos.z
		else:
			var kf := 1.0 - exp(-7.0 * dt)
			global_position.x += dx * kf
			global_position.z += dz * kf
	_yaw = rotate_toward(_yaw, _yaw_goal, _turn * dt)
	rotation.y = _yaw
	hover = move_toward(hover, _hover_goal, _hover_rate * dt)
	var g := _gy(global_position.x, global_position.z)
	global_position.y = g + hover
	_tick_plant(g, dt)
	_tick_wreck(dt)
	var off := Vector2(global_position.x - home.x, global_position.z - home.z)
	if off.length() > roam:
		off = off.normalized() * roam
		global_position.x = home.x + off.x
		global_position.z = home.z + off.y


func _physics_process(_dt: float) -> void:
	# 主角别钻进身体里（倒地时身子横在地上，不推）
	if player == null or not alive() or state == S.DOWN or state == S.RISE:
		return
	var c := global_position
	var p := player.global_position
	if p.y > c.y + push_h * s or p.y < c.y - 2.0:
		return
	var r := push_r * s
	var dv := Vector2(p.x - c.x, p.z - c.z)
	var dl := dv.length()
	if dl < r:
		var n := dv / dl if dl > 0.01 else Vector2(sin(_yaw), cos(_yaw))
		player.global_position.x = c.x + n.x * r
		player.global_position.z = c.z + n.y * r
		var vin := Vector2(player.velocity.x, player.velocity.z).dot(n)
		if vin < 0.0:
			player.velocity.x -= n.x * vin
			player.velocity.z -= n.y * vin


func _place_parts() -> void:
	for k: String in parts:
		var p: BkPart = parts[k]
		p.global_position = pt(k)
	if parts.has("core"):
		(parts["core"] as BkPart).mult = 1.6 if state == S.DOWN else 1.0


# ====================================================================
# 想下一招
# ====================================================================

func _tick_brain(dt: float) -> void:
	if tgt() == null:
		return
	var pp := tgt_pos()
	var d := _hd(pp, global_position)
	_turn = turn[mini(phase, turn.size() - 1)]
	_face_player(false)
	var want_move := d > approach and _move_t < 4.0
	if want_move:
		if state != S.MOVE:
			state = S.MOVE
			_loop_play(str(anim["walk"]), _spd())
		_move_t += dt
		global_position += _fwd() * move_spd * _spd() * dt
		_tick_steps(dt)
	elif state == S.MOVE:
		state = S.IDLE
		_loop_play(str(anim["idle"]), 1.0)
	_gap -= dt
	if _gap <= 0.0 and (not want_move or _move_t > 2.5):
		_move_t = 0.0
		_choose()


## 镜像的「想招」：不想，只跟着权威那份走 / 停、朝着目标（出招由 bk_net 转来的消息触发）
func _tick_mirror(dt: float) -> void:
	_turn = turn[mini(phase, turn.size() - 1)]
	_face_player(false)
	if _net_v > 1.2:
		if state != S.MOVE:
			state = S.MOVE
			_loop_play(str(anim["walk"]), _spd())
		_tick_steps(dt)
	elif state == S.MOVE:
		state = S.IDLE
		_loop_play(str(anim["idle"]), 1.0)


## 瞄准的人：target 还在就是它，不然是本机主角
func tgt() -> Node3D:
	if target != null and is_instance_valid(target):
		return target
	return player


func tgt_pos() -> Vector3:
	var t := tgt()
	return t.global_position if t != null else global_position


func tgt_center() -> Vector3:
	var t := tgt()
	if t == null:
		return global_position
	if t.has_method("center"):
		return t.call("center")
	return t.global_position + Vector3(0.0, 0.95, 0.0)


func tgt_vel() -> Vector3:
	var t := tgt()
	if t == null:
		return Vector3.ZERO
	var v: Variant = t.get("velocity")
	if v is Vector3:
		return v
	v = t.get("_vel")      # 远程玩家木偶的速度
	return v if v is Vector3 else Vector3.ZERO


func _tick_steps(dt: float) -> void:
	_step_t -= dt
	if _step_t > 0.0 or _feet_i.is_empty():
		return
	_step_t = walk_cycle / _spd() * 0.5
	_step_foot = (_step_foot + 1) % _feet_i.size()
	var fp := _sk.global_transform * _sk.get_bone_global_pose(_feet_i[_step_foot]).origin
	fp.y = _gy(fp.x, fp.z)
	_on_step(fp)
	_trample_t -= 1.0
	if _trample_t <= 0.0:
		_trample_t = 1.0
		_blast(global_position + _fwd() * 0.85 * s + Vector3.UP * 0.9 * s, 0.55 * s, 1.8, _fwd(), true)


func _choose() -> void:
	var d := _hd(tgt_pos(), global_position)
	var alt := tgt_center().y - global_position.y
	var opts := _weights(d, alt)
	var pool: Array = []
	var tot := 0.0
	for k: String in opts:
		if k == _last_atk or float(_cd.get(k, -99.0)) > _t:
			continue
		pool.append([k, float(opts[k])])
		tot += float(opts[k])
	if tot <= 0.0:
		# 全在冷却：退回权重最大的那招（不然站着发呆）
		var best := ""
		var bw := -1.0
		for k: String in opts:
			if float(opts[k]) > bw:
				bw = float(opts[k])
				best = k
		if best == "":
			_gap = 0.5
			return
		attack(best)
		return
	var x := randf() * tot
	for e: Array in pool:
		x -= float(e[1])
		if x <= 0.0:
			attack(str(e[0]))
			return
	attack(str((pool[pool.size() - 1] as Array)[0]))


## 当前阶段的动画速度
func _spd() -> float:
	return speed[mini(phase, speed.size() - 1)]


## 一招开始：进 ATTACK、记冷却 cd 秒、计数
func _begin(nm: String, cd: float) -> void:
	state = S.ATTACK
	atk = nm
	_n += 1
	_cd[nm] = _t + cd
	_last_atk = nm
	stat[nm] = int(stat.get(nm, 0)) + 1


## delay 秒后这招收尾（期间被打断 / 又出了别的招就不管）
func _end_at(delay: float) -> void:
	var n := _n
	_at(delay, func() -> void:
		if state == S.ATTACK and _n == n:
			state = S.IDLE
			atk = ""
			_gap = gap[mini(phase, gap.size() - 1)] * randf_range(0.8, 1.25)
			_loop_play(str(anim["idle"]), 1.0, 0.35))


## 打断：没放出去的全取消、地上还没砸下来的预警收掉（已经放出去的冲击波 / 飞弹照样飞）
func _cancel() -> void:
	_jobs.clear()
	for n in _live_fx:      # 不写类型：特效节点会自己到时释放（带类型的循环变量赋到已释放的节点会报错）
		if is_instance_valid(n):
			(n as Node).queue_free()
	_live_fx.clear()
	atk = ""


## 记一个「招被打断就收掉」的预警节点
func _live(n: Node3D) -> Node3D:
	_live_fx.append(n)
	return n


# ====================================================================
# 打主角 / 公共
# ====================================================================

## 打主角：同一个 tag 只中一次；被无敌躲掉（-1）不记，下一帧还在里面还会再判
func _hit(tag: String, info: Dictionary, from: Vector3) -> bool:
	if _hit_tags.has(tag) or director == null:
		return false
	var r := int(director.call("hit_player", info, from))
	if r < 0:
		return false
	_hit_tags[tag] = _t
	if r == 0:
		stat["hits"] = int(stat["hits"]) + 1
	else:
		stat["blocked"] = int(stat["blocked"]) + 1
	return true


## 贴地的圆柱冲击波（预警 = 波自己；跳起来、飞高、闪避 / 瞬身的无敌都躲得开）：每帧判一圈、一路挖楼脚
func _shock(c: Vector3, r0: float, v: float, tag: String, h := 3.6, dmg := 14.0, life := 1.15) -> void:
	BkFx.wave(c, r0, v, h, life)
	var st := {"next": 0.0}
	BkFx.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var r := r0 + v * t
		var pp := player.global_position
		if absf(_hd(pp, c) - r) < 1.7 and pp.y - c.y < h - 0.4 and pp.y > c.y - 2.0:
			_hit(tag, {"dmg": dmg, "heavy": false, "kb": 14.0, "launch": "up", "jump": true}, Vector3(c.x, pp.y, c.z))
		if r >= float(st["next"]):
			st["next"] = r + 6.0
			if wreck != null:
				wreck.call("ring", c, r, c.y + 2.5, 8.0, 5.0, 2.4))


## 砸地 / 落地的一整套：空间波动 + 碎块 + 火瓣 + 焦痕 + 镜头震 + 声音 + 拟声字
func _impact_fx(p: Vector3, r: float, power: float, word: String) -> void:
	BkFx.boom(p + Vector3.UP * 1.0, r)
	BkFx.shards(p + Vector3.UP * 1.0, 1.6, 6 if mobile else 11)
	BkFx.petals(p, r * 0.7, 6 if mobile else 8)
	BkFx.scorch(p, r * 1.1)
	_cam(p, 0.6 * power)
	Sfx.play("slam", 3.0, 0.55)
	Sfx.play("quake", 0.0, 0.75)
	Sfx.play("rock_break", -2.0, 0.7)
	if word != "":
		ComicSfx.pop(p + Vector3.UP * r * 0.55, word, {"size": 1.5, "tilt": -0.1})


## 镜头震：离得越近晃得越狠（140 米外只剩一点）
func _cam(p: Vector3, k: float) -> void:
	if player == null or player.cam == null:
		return
	var d := player.global_position.distance_to(p)
	var f := clampf(1.0 - d / 140.0, 0.12, 1.0) * k
	player.cam.add_trauma(f)
	if f > 0.3:
		player.cam.fov_punch(-3.0 * f)


## 出招前的低沉预警声（远处也听得见）
func _warn(_p: Vector3) -> void:
	Sfx.play("fj_warn", -5.0, 0.55)


## Boss 自己的重击点：不管有没有楼都炸，排进拆场景队列
func _blast(p: Vector3, r: float, power: float, dir: Vector3, quiet: bool) -> void:
	if wreck != null:
		wreck.call("hit", p, r, power, dir, quiet, false, true)


func _face_player(snap: bool) -> void:
	if tgt() == null:
		return
	var d := _flat(tgt_pos() - global_position)
	if d.length_squared() < 1e-4:
		return
	_yaw_goal = atan2(-d.x, -d.z)
	if snap:
		_yaw = _yaw_goal
		rotation.y = _yaw


func _fwd() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw))


func _gy(x: float, z: float) -> float:
	if level != null and level.has_method("ground"):
		return float(level.call("ground", x, z))
	return 0.0


static func _flat(v: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD


static func _hd(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ====================================================================
# 挨打
# ====================================================================

## 部位挨了一下（bk_part._take 转来）。返回 0 打中（含无敌时的「当」一下）/ -1 无效
func part_hit(p: BkPart, info: Dictionary, from: Node) -> int:
	# 在暴击抽样之前就拒绝本机命中，镜像不能上报伤害或归属。
	if room_mirror:
		return -1
	if not alive():
		return -1
	var dmg := float(info.get("dmg", 0.0))
	if dmg <= 0.0:
		return 0
	var c := p.global_position
	if invuln():
		_crk.warm(0.25)
		Vfx.glint(c, Color(1.0, 0.85, 1.0), 2.0)
		return 0
	# 2026-12-14 通用暴击：本机主角打的才掷；一招扫到好几个部位时同一帧只掷一次（key = 这只首领）。镜像上也掷——乘过的伤害照常发给权威
	_crit = false
	if Crit.mine(from):
		dmg = Crit.hit(dmg, get_instance_id())
		_crit = Crit.take()
	_took = [p, from, bool(info.get("heavy", false))]
	if puppet:
		return _part_hit_mirror(p, dmg, c, from)
	# 有自己血的部位：先扣它自己的
	if p.own_max > 0.0 and not p.broken:
		p.own_hp = maxf(p.own_hp - dmg, 0.0)
		if p.own_hp <= 0.0:
			_break_part(p)
	if p.has_meta("detached"):
		_flash_part(c, dmg, p.mult)       # 召唤物 / 离体的部位：只扣它自己的血
		return 0
	var k := p.mult * _dmg_k()
	var eff := dmg * k
	# 一下打中好几个部位（范围招）：同一个出手方、同一帧只算最重的那一处
	var f := Engine.get_process_frames()
	if f != _dd_frame:
		_dd.clear()
		_dd_frame = f
	var key := from.get_instance_id() if from != null else 0
	var prev := float(_dd.get(key, 0.0))
	if eff <= prev:
		return 0
	_dd[key] = eff
	eff -= prev
	var floor_hp := 0.0
	if phase < phase_at.size():
		floor_hp = phase_at[phase] * max_hp
	var before := hp
	hp = maxf(hp - eff, floor_hp)
	dmg_taken += before - hp
	my_dmg += eff
	_flash_part(c, eff, k)
	if phase < phase_at.size() and hp <= floor_hp:
		_shift(phase + 1)
	elif hp <= 0.0:
		_die()
	return 0


## 镜像上挨打：数字照出、血先在本地扣（不扣穿阶段血线、不扣到 0），部位自己的血也先扣（不碎）——碎不碎 / 转不转 / 死不死等权威
func _part_hit_mirror(p: BkPart, dmg: float, c: Vector3, from: Node) -> int:
	if p.own_max > 0.0 and not p.broken:
		p.own_hp = maxf(p.own_hp - dmg, 1.0)
	if p.has_meta("detached"):
		_flash_part(c, dmg, p.mult)
		net_hit.emit(str(p.name), 0.0, dmg)
		return 0
	var k := p.mult * _dmg_k()
	var eff := dmg * k
	var f := Engine.get_process_frames()
	if f != _dd_frame:
		_dd.clear()
		_dd_frame = f
	var key := from.get_instance_id() if from != null else 0
	var prev := float(_dd.get(key, 0.0))
	if eff <= prev:
		return 0
	_dd[key] = eff
	eff -= prev
	var floor_hp := phase_at[phase] * max_hp if phase < phase_at.size() else 0.0
	var before := hp
	hp = maxf(hp - eff, maxf(floor_hp, 1.0))
	dmg_taken += before - hp
	my_dmg += eff
	_flash_part(c, eff, k)
	net_hit.emit(str(p.name), eff, dmg if p.own_max > 0.0 else 0.0)
	return 0


## 权威：别人打在他那份镜像上的一下（bk_net 收到后调）。part = 部位节点名；eff = 已乘过倍率的本体伤害；raw = 打部位自己血的原始伤害
func net_damage(part: String, eff: float, raw: float) -> void:
	if room_mirror:
		return
	if puppet or not alive() or invuln():
		return
	var p := get_node_or_null(part) as BkPart if part != "" else null
	if p != null and raw > 0.0 and p.own_max > 0.0 and not p.broken:
		p.own_hp = maxf(p.own_hp - raw, 0.0)
		if p.own_hp <= 0.0:
			_break_part(p)
	if eff <= 0.0 or not alive() or invuln():
		return
	var floor_hp := phase_at[phase] * max_hp if phase < phase_at.size() else 0.0
	var before := hp
	hp = maxf(hp - eff, floor_hp)
	dmg_taken += before - hp
	_crk.warm(0.5)
	if p != null and not p.has_meta("detached"):
		_crack_at(p, p.global_position - body_mid(), 0.3, false)
	if phase < phase_at.size() and hp <= floor_hp:
		_shift(phase + 1)
	elif hp <= 0.0:
		_die()


## 镜像：照权威的消息执行（出招 / 碎部位 / 转阶段 / 收大招 / 死）
func net_apply(kind: String, data: Array) -> void:
	if not puppet:
		return
	match kind:
		"a":
			if data.size() >= 1 and alive():
				_net_go = true
				attack(str(data[0]))
				_net_go = false
		"pb":
			var p := get_node_or_null(str(data[0])) as BkPart if data.size() >= 1 else null
			if p != null and not p.broken:
				p.own_hp = 0.0
				_break_part(p)
		"ph":
			if data.size() >= 1 and int(data[0]) > phase:
				hp = minf(hp, phase_at[phase] * max_hp if phase < phase_at.size() else hp)
				_shift(int(data[0]))
		"ue":
			if state == S.ULT:
				_ult_end(false)
		"die":
			if state != S.DYING and state != S.DEAD:
				_die()


## 本体受伤倍率（大招时硬一点之类）：默认 1
func _dmg_k() -> float:
	return 1.0


## 受击的样子全在这儿（2026-12-16 负责人嫌整身闪白「太不优雅美观」）：打中哪儿哪儿裂 + 轮廓亮一点 + 身子顺着劲微微一仰
func _took_fx() -> void:
	if _took.is_empty() or not is_instance_valid(_took[0]):
		return
	var p: BkPart = _took[0]
	var heavy: bool = _took[2]
	if p.has_meta("detached"):
		return                       # 召唤物不在身子上：它自己有命中星芒，别让本体跟着亮
	var to := Vector3.ZERO
	var from: Variant = _took[1]
	if is_instance_valid(from) and from is Node3D:
		to = ((from as Node3D).call("center") as Vector3 if (from as Node3D).has_method("center") else (from as Node3D).global_position) - p.global_position
	if to.length_squared() < 0.04:
		to = p.global_position - body_mid()
	var mine: bool = is_instance_valid(from) and (from == player or not (from is Node3D))
	_crack_at(p, to, 1.0 if heavy else 0.5, mine)
	if mine and _lean_t >= 0.1 and not _still():
		_lean_t = 0.0
		var f := _flat(-to)
		_lean_v += Vector2(f.x, f.z) * (0.3 if heavy else 0.13)


func _crack_at(p: BkPart, to: Vector3, k: float, mine: bool) -> void:
	var n := to.normalized() if to.length_squared() > 1e-4 else _fwd()
	var r := clampf(p.body_r, 1.5, 3.6)
	_crk.add(p, p.global_position + n * p.body_r * 0.7 + _perp2(n) * r * 0.35, n, r * lerpf(1.1, 1.75, k), k, mine)


## 连打不能都裂在同一个点上：在打的那一面上随便偏一点
static func _perp2(n: Vector3) -> Vector3:
	var a := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	return (a * randf_range(-1.0, 1.0) + n.cross(a) * randf_range(-1.0, 1.0))


func body_mid() -> Vector3:
	return global_position + Vector3.UP * height * 0.5


## 倒地 / 登场 / 死的时候身子不跟着仰
func _still() -> bool:
	return state == S.RISE or state == S.DOWN or state == S.DYING or state == S.DEAD


func _tick_lean(dt: float) -> void:
	_lean_t += dt
	if _lean == Vector2.ZERO and _lean_v == Vector2.ZERO:
		return
	var h := minf(dt, 0.04)
	_lean_v += (-_lean * 420.0 - _lean_v * 17.0) * h
	_lean = (_lean + _lean_v * h).limit_length(0.014)
	if _lean.length() < 1e-4 and _lean_v.length() < 2e-3:
		_lean = Vector2.ZERO
		_lean_v = Vector2.ZERO
		return
	if _lean.length_squared() < 1e-12:
		return      # 正好摆过正中的那一帧没有倾斜轴
	_lean_m0 = _m.transform
	_lean_on = true
	var ax := global_basis.orthonormalized().inverse() * Vector3(_lean.y, 0.0, -_lean.x)
	_m.transform = Transform3D(Basis(ax.normalized(), _lean.length()), Vector3.ZERO) * _m.transform


## 受击参数写给哪些材质：一般就是叠加层；自己换了身体材质、分好几份的（渊瞳 se_eye.mats）全写
func _hit_mats() -> Array:
	var ms: Variant = get("mats")
	return ms if ms is Array and not (ms as Array).is_empty() else [_ov]


func _flash_part(c: Vector3, eff: float, k: float) -> void:
	_took_fx()
	var col := Color(1.0, 0.85, 0.5) if k >= 1.15 else Color(1.0, 0.95, 1.0)
	Vfx.damage_number(c + Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 2.5), 0.0), EnemyDummy.shown_dmg(self, eff), col, {"heavy": k >= 1.15, "crit": _crit})


func _break_part(p: BkPart) -> void:
	if not puppet:
		net_event.emit("pb", [str(p.name)])
	p.broken = true
	p.set_foe(false)
	var c := p.global_position
	BkFx.shards(c, 2.2, 10 if mobile else 18)
	BkFx.boom(c, 9.0)
	Sfx.play("shatter", 3.0, 0.6)
	_cam(c, 0.5)
	Combat.hitstop(0.12, 0.0)
	part_broken.emit(p.part)
	_on_part_broken(p)


## 破绽：踉跄 → 倒地（核心 ×1.6）→ 爬起来
func _down(sec: float) -> void:
	_cancel()
	state = S.DOWN
	down_left = sec
	_hover_goal = 0.0
	_hover_rate = 60.0
	_play(str(anim["hurt"]), 1.0, 0.1)
	downed.emit(sec)
	_at(0.35, func() -> void: _play(str(anim["down"]), 0.85, 0.15))
	_at(0.35 + down_fall / 0.85, func() -> void:
		var back := global_position + Basis(Vector3.UP, _yaw) * Vector3(0.0, 0.0, 1.7 * s)
		back.y = _gy(back.x, back.z)
		_on_fall(back))
	_at(sec, func() -> void:
		_play_back(str(anim["down"]), 0.9))
	_at(sec + down_len / 0.9, func() -> void:
		state = S.IDLE
		_gap = 0.8
		_hover_goal = 0.0
		_hover_rate = 9.0
		_loop_play(str(anim["idle"]), 1.0, 0.3))


func _shift(to: int) -> void:
	if not puppet:
		net_event.emit("ph", [to])
	_cancel()
	state = S.SHIFT
	phase = to
	phase_changed.emit(to)
	_loop_play(str(anim["roar"]), 0.9)
	Sfx.play(snd_roar, 2.0)
	for i in 3:
		_at(0.25 * float(i), func() -> void:
			Vfx.space_ring(aim_point(), (1.2 + 0.6 * float(i)) * s, col_main, 0.6, 0.07)
			_cam(global_position, 0.3))
	_on_shift(to)


# ====================================================================
# 击败
# ====================================================================

func _die() -> void:
	if not puppet:
		net_event.emit("die", [])
	_cancel()
	state = S.DYING
	hp = 0.0
	for p: BkPart in parts.values():
		p.set_foe(false)
	_hover_goal = 0.0
	_hover_rate = 20.0
	_veins_goal = 1.0
	Combat.hitstop(0.25, 0.0)
	Combat.slowmo(0.25, 0.5, 0.6)
	Sfx.play(snd_roar, 2.0, 0.85)
	_play(str(anim["hurt"]), 0.8, 0.1)
	_at(0.4, func() -> void: _play(str(anim["down"]), 0.7, 0.15))
	_at(0.4 + down_fall / 0.7, func() -> void:
		var back := global_position + Basis(Vector3.UP, _yaw) * Vector3(0.0, 0.0, 1.7 * s)
		back.y = _gy(back.x, back.z)
		_impact_fx(back, s, 1.0, "")
		_blast(back + Vector3.UP * 3.0, 14.0, 3.5, Vector3.DOWN, false))
	_at(3.6, func() -> void:
		_on_shatter(aim_point())
		died.emit())
	_at(4.2, func() -> void:
		state = S.DEAD
		set_physics_process(false))


# 不调用 rise、attack 或复活入口，避免表演动作触发本地拆楼、助战及结算。
func room_pose(frame: Dictionary) -> void:
	if not room_mirror:
		return
	max_hp = float(frame.maxHp)
	hp = float(frame.hp)
	phase = int(frame.phase)
	visible = frame.state not in ["dead", "removed", "dormant"]
	global_position = Vector3(frame.x, frame.y, frame.z)
	rotation.y = float(frame.yaw)
	var clip := str(frame.clip)
	if _anim != null and _clips.has(clip):
		if _cur_clip != clip:
			_play(clip, 1.0, 0.0)
		_anim.seek(float(frame.time), true)
