extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「金刚佛掌」（2026-11-30，设计 _tasks/inherit/fozhang/DESIGN.md）：传承中顶替英雄 kit 的技能脚本（fruit_layer 换 player.kit）。
## 框架的事（技能表从 def 读、熟练门控、按槽觉醒、熟练伤害倍率、转发英雄 kit、终结收尾）在 kit_inherit.gd，这里只写佛掌自己的招和画面。
## 技能表 / 招式表在 def_fozhang.gd，姿势在 poses_fozhang.gd，法相在 faxiang.gd，联机外形在 fozhang_look.gd。
##
## 核心串联：佛印（_marks）—— E 掌印 / 千手每一掌 / 法相第四掌打中挂一枚（5 秒、1 层、再中刷新；头顶一枚青铜卍，只在本机画）。
##   Z 对有佛印的目标：抓取 10 → 16 米、伤害 +0.3、消耗佛印。法相中的掌击打到有佛印的 = 印爆（+0.4、硬直 0.4），消耗佛印。
## 四招：
##   E 佛光掌   按住蓄力（霸体，最多 0.8 秒），松手推出一枚掌印直飞 22 米（宽 3 → 4.5 米、0.8 → 1.2，蓄满破防）。法相中 = 天降掌（目标处 4 米圈）
##   Z 金刚伏魔 瞬身前扑抓人（投技：判定带 brk + grab，护体挡不住）→ 自动接提起翻身砸地（合计 1.4）；抓空 = 收招加罚 0.4 秒、不能闪现取消
##   Q 不动明王 1.2 秒架势（借 air_melee 的 GUARD + parry_t 撑住）：受伤 −60%，近身打中自动反震（0.6、硬直 0.8，0.35 秒内只反一次）；
##              结束一圈小震波（5 米、0.4）。投技 / 带破防的近身重手直接破架（照常结算，护体被破）；架势中不能动（move_k = 0）
##   R 法天象地 10 秒法相：M1 五段换成法相掌击（_fx_moves：判定 +1.2 米、每下 +0.15、第四掌挂印、打有印的印爆），E 变天降掌、Z 远 4 米、
##              Q 反震成圈；受伤 −20%、不能闪现（blink_locked）、移动 −25%（move_k），联机状态位 FORM_BIT（对面画法相、受击框 +0.5 米）。
##              再按 R = 法相一掌镇地（6 米、0.9）提前收；冷却 16 秒从法相结束算（法相期间 R 的冷却 0.6 秒后归零 = 可以收）
## 觉醒（按槽）：E 千手佛光（扇形 6 掌）· Z 伏魔金刚（抓中连摔三次 2.4）· Q 金钟罩（5 米钟 2 秒：−70%、钟外弹道弹回、承受 3.0 就碎、结束钟鸣 1.0）·
##   R 如来神掌（终结：rulai_palm.gd 的 RulaiPalm.play(kit, 落点, 赤金)，它发 finished；它要落掌判伤害时调本脚本的 rulai_land(pos)，
##   不调就在 finished 时补判一次；没有那个文件就退回简易的一掌拍地）。放完 finish_all()。
## 被动 金刚身：传承中被打的击退 / 击飞速度 ×0.7（投技 —— info 带 grab 的 —— 不减）。
## 受击钩子：air_melee.receive_attack 开头问 player.kit.hurt_hook(src, info)（{} 照常 / {"res": n} 已结算 / {"info": 新参数}）；
##   另两个钩子 blink_locked()（air_melee.can_blink）、move_k()（air_melee.move_mul）；联机状态位 net_bits()（fruit_layer.net_bits）。
## 伤害一律走 _hit_one（kit_inherit：乘熟练倍率，PvP 封顶）。真人的起身保护 / 连段上限在对面结算（remote_player._send / air_melee._pvp_took）。
## 联机画面号段 130 ~ 159（HeroFx.KITS），别人那边只画不判伤害。不加 @rpc。
##
## 第二版画面（2026-11-30 晚，用户打回第一版：「普通状态下，都看不出来用了传承……特效也看不清……大招飞掌……一点压迫都没」；
## 设计 DESIGN.md「第二版」，手法照 _tasks/vfx/传承特效手册.md）。机制、数值、PvP 规则不变，只换画面：
##   常驻外形 fz_body.gd（金刚臂铠 / 绕身念珠 / 步步生莲 / 朱砂卍 / 青铜描边）· E 大手印 fz_palm.gd · Z 金刚臂 fz_arm.gd ·
##   Q 明王火光 fz_mandorla.gd · R 金刚法相 fz_faxiang.gd（红火金刚模型）· 公共画面 fz_fx.gd · 如来神掌的落掌前压迫在 rulai_palm.gd。
## 故意不写 class_name。

const FzDef := preload("res://scripts/inherit/fozhang/def_fozhang.gd")
const Faxiang := preload("res://scripts/inherit/fozhang/faxiang.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const InheritCine := preload("res://scripts/inherit/inherit_cine.gd")
const SH_BODY := preload("res://shaders/fozhang_faxiang.gdshader")
const SH_DEPTH := preload("res://shaders/fozhang_faxiang_depth.gdshader")
const SH_PALM := preload("res://shaders/fozhang_palm.gdshader")
const PALM_MASK := preload("res://assets/inherit/fozhang/palm_mask.png")      # 工作者 B 画的掌形遮罩（只读借用）
const PRINT_K := 1.83         # 掌印方片的边长 ÷ 掌宽（遮罩图 19.2 米见方、掌连拇指宽约 10.5 米）
const RP_W := 10.5            # rulai_palm.palm_mesh() 那只方块巨掌连拇指多宽（米）
const DARK := Color(0.24, 0.12, 0.08)
const RULAI_PATH := "res://scripts/inherit/fozhang/rulai_palm.gd"
const AwakenCineS := preload("res://scripts/awaken_cine.gd")
const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const FzBody := preload("res://scripts/inherit/fozhang/fz_body.gd")
const FzPalm := preload("res://scripts/inherit/fozhang/fz_palm.gd")
const FzArm := preload("res://scripts/inherit/fozhang/fz_arm.gd")
const FzMandorla := preload("res://scripts/inherit/fozhang/fz_mandorla.gd")
const FzFaxiang := preload("res://scripts/inherit/fozhang/fz_faxiang.gd")

const BRONZE: Color = FzDef.BRONZE
const CHIJIN: Color = FzDef.CHIJIN
const TANZI: Color = FzDef.TANZI
const ROCK: Array = [Color(0.5, 0.47, 0.42), Color(0.38, 0.36, 0.34), Color(0.62, 0.58, 0.5), Color(0.3, 0.29, 0.3)]

# ---- 佛印 ----
const MARK_T := 5.0
# ---- E 佛光掌 ----
const PALM_RANGE := 22.0
const PALM_W := 1.5           # 判定半宽（宽约 3 米）
const PALM_W_FULL := 2.25     # 蓄满（宽 4.5 米）
const PALM_SPD := 46.0        # 掌印飞多快（22 米约 0.48 秒：看得见、侧移躲得开）
const PALM_DMG := 0.8
const PALM_DMG_FULL := 1.2
const E_MIN := 0.14           # 点按也要先收掌这么久
const E_FULL := 0.8           # 按满这么久 = 蓄满（= 招式表 fz_e 的 hit）
# ---- Z 金刚伏魔 ----
const Z_R := 10.0
const Z_R_MARK := 16.0
const Z_FX_BONUS := 4.0
const Z_MAX := 18.0           # 法相中有佛印也最多 18 米（不是 16 + 4）
const Z_KEEP := 4.5           # 抓住以后到砸下去之间人离开这么远（闪走了 / 被别的打飞）= 没抓牢，不砸
## 投技的记号：联机的命中包只带 dmg / dir / kb / heavy / launch / ranged + brk / pstun / freeze，带不过 grab ——
## 抓取和摔的每一下 pstun 的第三位小数是 7（x.xx7），受击方（hurt_hook）认它 = 投技：金刚身不减它的击退、不动明王照样被破架
const GRAB_TAG := 0.007
const Z_REACH := 2.2          # 判定那一刻离目标表面多近算抓住
const Z_CATCH := 0.2          # 抓住那一下（0.2）+ 砸地（1.2）= 1.4
const Z_SLAM := 1.2
const Z_MARK_BONUS := 0.3
const Z_WHIFF := 0.4          # 抓空：收招加这么多（招式 end 0.5 × 0.8 + 0.4 ≈ 判定后 0.6 秒），期间不能闪现取消
# ---- Q 不动明王 ----
const Q_T := 1.2
const Q_TAKE := 0.4
const Q_CTR := 0.5           # 2026-11-30 打磨：0.6 → 0.5、硬直 0.8 → 0.6、每次架势最多反 2 下（原来 0.35 秒一下不限次）
const Q_CTR_STUN := 0.6
const Q_CTR_GAP := 0.2
const Q_CTR_MAX := 2
const Q_LOCK := 0.5           # 起架这么久之内按攻击 / 技能不取消架势（按键进缓冲），不让它当白给的反手
const Q_END_R := 5.0
const Q_END_DMG := 0.4
const Q_FX_R := 5.0           # 法相中反震成圈的半径
# ---- R 法天象地 ----
const FX_T := 10.0
const FX_TAKE := 0.8
const FX_MOVE := 0.75
const FX_MIN_T := 0.6         # 升起这么久以后才能再按 R 收
const FX_END_R := 6.0
const FX_END_DMG := 0.9
const FX_M1_DMG := 0.15
const FX_M1_REACH := 1.2      # 拳脚判定多够这么远（默认够得着约 1.7 米 + 体型：+1.2 ≈ +60%）
const FX_BURST := 0.4
const FX_BURST_STUN := 0.4
const FX_SKY_R := 4.0
const FX_SKY_DMG := 0.9
const R_CD := 16.0
# ---- 被动 金刚身 ----
const KB_TAKE := 0.7
# ---- 觉醒 ----
const AE_N := 6
const AE_DMG := 0.35
const AE_ANG := [-0.5, 0.5, -0.27, 0.27, -0.09, 0.0]      # 六掌的方向（弧度，左右交替往里收，最后一掌正前方推飞）
const AE_GAP := 0.11
const AZ_CATCH := 0.3
const AZ_SLAM := [0.6, 0.6, 0.9]     # 合计 0.3 + 2.1 = 2.4
const BELL_R := 5.0
const BELL_VIS := 2.4         # 画面上那口钟的半径（判定照旧 5 米：镜头在人身后 5 米上下，画 5 米的钟镜头就在钟壁上）
const BELL_T := 2.0
const BELL_TAKE := 0.3
const BELL_HP := 3.0
const BELL_END_DMG := 1.0
const BELL_REFLECT := 0.5
const RULAI_R := 9.0
const RULAI_DMG := 3.0
const RULAI_SEEK := 40.0
const RULAI_WARN := 1.0

## 联机状态位：法相中（fruit_layer.net_bits 拼进 pvp_flags；remote_player 认：挂法相、受击框放大）
const FORM_BIT := 1 << 17

## 联机画面号（130 ~ 159）
const FX_EAT := 130           # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := 131           # 传承结束
const FX_PALM := 132          # 掌印：pos 起点，dir 方向，roll = 半宽 + 1000 × 觉醒
const FX_CATCH := 133         # 抓住：pos 接触点，dir 前方
const FX_SLAM := 134          # 砸地：pos 落点，roll = 大小 + 1000 × 觉醒
const FX_STANCE := 135        # 起架势：pos 人，roll 0 不动明王 / 1 金钟罩
const FX_COUNTER := 136       # 反震：pos 人，dir 朝来犯者，roll 半径（0 = 单体）
const FX_FX_ON := 137         # 法相升起：pos 人
const FX_FX_END := 138        # 法相镇地：pos 圆心，roll 半径
const FX_SKY := 139           # 天降掌：pos 落点，roll 半径
const FX_M1 := 140            # 法相掌击打中：pos 接触点，dir 方向，roll 1000 = 觉醒
const FX_HANDS := 141         # 千手：pos 人，dir 前方
const FX_BELL_BREAK := 142    # 金钟碎：pos 钟心
const FX_RULAI := 143         # 如来神掌落掌（简易版画面）：pos 落点
const FX_STANCE_END := 144    # 架势收：pos 人，roll 0 不动明王震波 / 1 钟鸣
const FX_PALM_HIT := 145      # 掌印打中：pos 接触点，dir 方向，roll = 半宽 + 1000 × 觉醒
const FX_ARM := 146           # 第二版：金刚臂从裂口伸出去：pos 裂口，dir 伸向，roll = 伸多远 + 1000 × 觉醒

# hero_kit / _fin_pending / _gen 在 kit_inherit.gd
var _clock := 0.0
var _marks := {}              # 实例 id → {"wr": WeakRef, "t": 剩余秒, "node": 头顶的卍}
var _palms: Array = []        # 飞着的掌印：{o, d, len, w, dist, info, hit, gen, aw}
var _e_on := false            # E 正在收掌蓄力（还没推出去）
var _e_input := false         # 这一下是真按键按下去的（松手看 Input）
var _e_rel := -1.0            # 松手那一刻蓄了多久（-1 = 还按着）
var _e_k := 0.0               # 推出去那一掌的蓄力档 0 … 1
var _e_cue := false           # 蓄满的那一下亮过没有
var _grab := {}               # 抓住的人：{wr, marked, aw, n}
var _stance := ""             # "" / "q" 不动明王 / "bell" 金钟罩
var _st_t := 0.0
var _st_dur := 0.0
var _st_ctr := -10.0
var _st_n := 0                # 这一架反了几下（最多 Q_CTR_MAX）
var _e_glyph: MeshInstance3D = null      # 蓄力时手上那枚越来越大的掌印
var _fcam_k := 0.0            # 法相中镜头往后上拉的程度（0 ~ 1，平滑）
var _fcam_own := false
var stat_cam := {"max_k": 0.0}
var _bell: Node3D = null
var _bell_hp := 0.0
var _bell_c := Vector3.ZERO
var _fx: Node3D = null        # 法相（faxiang.gd；方块人没有模型 = null，玩法照旧）
var _fx_on := false
var _fx_t := 0.0
var _fx_age := 0.0
var _rulai: Node = null
var _rulai_done := true
var _rulai_pos := Vector3.ZERO
var _aw_look := false
var _wave_t := 0.0
var last_hurt := {}           # 自检：最近一次受击钩子的结果 {kind, take, ctr}
# ---- 第二版画面节点 ----
var _palm_n: Node3D = null    # 正在蓄力的大手印（fz_palm.gd，还没推出去）
var _arm_n: Node3D = null     # 金刚臂（fz_arm.gd）
var _mand: Node3D = null      # 明王火光（fz_mandorla.gd）
var _beads_t := 0.0           # 念珠回到绕圈的倒计时（> 0 在数）


func _init() -> void:
	stat = {"eat": 0, "palm": 0, "palm_hits": 0, "palm_k": 0.0, "mark": 0, "mark_used": 0, "grab": 0, "grab_ok": 0, "grab_whiff": 0, "grab_far": 0.0,
		"slam": 0, "slam_hits": 0, "q": 0, "q_take": 0.0, "q_hits": 0, "q_ctr": 0, "q_break": 0, "q_end": 0, "q_end_hits": 0,
		"fx": 0, "fx_end": 0, "fx_slam_hits": 0, "fx_m1": 0, "burst": 0, "sky": 0, "sky_hits": 0, "ae": 0, "ae_hits": 0,
		"bell": 0, "bell_reflect": 0, "bell_break": 0, "rulai": 0, "rulai_hits": 0, "rulai_path": "", "blast": 0, "kb_cut": 0, "fx_take": 0}


# ---------- 小工具 ----------

static func _pal_col(aw: bool) -> Color:
	return CHIJIN if aw else BRONZE


static func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else fb


## 地面高度（静态版：联机画面也要用）
static func _floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return -INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(p.x, p.z))
	return 0.0


func _wreck(pos: Vector3, r: float, power: float, dir := Vector3.ZERO) -> void:
	stat["blast"] = int(stat["blast"]) + 1
	blast(pos, r, power, dir)


## 范围判定（同 kit_base.hit_area，但交出打中了谁：挂佛印 / 统计要用）
func _area(center: Vector3, r: float, info: Dictionary, skip: Array = []) -> Array:
	var out: Array = []
	for e in Proj.targets(player.get_tree()):
		if skip.has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - center
		if d.length() > r + Proj.body_r(e):
			continue
		var one := info.duplicate()
		if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
			one["dir"] = d.normalized() if d.length_squared() > 0.01 else Vector3.UP
		one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
		if _hit_one(e, one) >= 0:
			out.append(e)
	return out


func _cam() -> Node:
	return player.cam if player != null else null


## 第二版的常驻外形节点（fz_body.gd；没挂 / 已经在摘 = null）
func _fzb() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return FzBody.of(player.hero)


## 念珠：orbit / shield / hide / burst；back > 0 = 这么多秒后自己回到绕圈
func _beads(mode: String, back := 0.0) -> void:
	var b := _fzb()
	if b != null:
		b.call("beads_mode", mode)
	_beads_t = back


static func _valid(n: Variant) -> bool:
	return n != null and is_instance_valid(n) and (n as Node).is_inside_tree()


# ---------- 给框架 / 界面 ----------

func skill_name(i: int) -> String:
	if _fx_on and not _aw(i):
		if i == 0:
			return "天降掌"
		if i == 3:
			return "收法相"
	return super.skill_name(i)


func touch_text(i: int) -> String:
	if _fx_on and not _aw(i):
		if i == 0:
			return "降"
		if i == 3:
			return "收"
	return super.touch_text(i)


## 联机状态位（fruit_layer.net_bits 拼进去）：法相中
func net_bits() -> int:
	return FORM_BIT if _fx_on else 0


## air_melee.can_blink 问：法相中不能闪现
func blink_locked() -> bool:
	return _fruit_on() and _fx_on


## air_melee.move_mul 乘：架势中不能动，法相中慢 25%
func move_k() -> float:
	if not _fruit_on():
		return 1.0
	if _stance != "":
		return 0.0
	return FX_MOVE if _fx_on else 1.0


## air_melee._consume 问：架势刚起的 Q_LOCK 秒内攻击键不取消它（按键留在缓冲里）
func attack_locked() -> bool:
	return _fruit_on() and _stance != "" and _st_t < Q_LOCK


func faxiang_on() -> bool:
	return _fx_on


func stance() -> String:
	return _stance


# ---------- 佛印 ----------

func _marked(e: Variant) -> bool:
	if not is_instance_valid(e):
		return false
	return _marks.has((e as Object).get_instance_id())


func _mark(e: Variant) -> void:
	if not is_instance_valid(e) or not Proj.alive(e as Node3D):
		return
	var id := (e as Object).get_instance_id()
	stat["mark"] = int(stat["mark"]) + 1
	var col := _col()
	if _marks.has(id):
		var m0: Dictionary = _marks[id]
		m0["t"] = MARK_T
		var n0: Variant = m0.get("node")
		if is_instance_valid(n0):
			var tw0 := (n0 as Node3D).create_tween()
			(n0 as Node3D).scale = Vector3.ONE * 1.6
			tw0.tween_property(n0, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	var n := _mark_node(col)
	if n != null:
		n.global_position = _mark_pos(e as Node3D)
		n.scale = Vector3.ONE * 0.2
		n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_marks[id] = {"wr": weakref(e), "t": MARK_T, "node": n}
	Sfx.play("perfect", -14.0, 1.6)


## 用掉佛印（有才返回 true）：印碎一下
func _consume_mark(e: Variant) -> bool:
	if not _marked(e):
		return false
	var id := (e as Object).get_instance_id()
	var m: Dictionary = _marks[id]
	_marks.erase(id)
	stat["mark_used"] = int(stat["mark_used"]) + 1
	var n: Variant = m.get("node")
	if is_instance_valid(n):
		var p := (n as Node3D).global_position
		Vfx.glint(p, Color.WHITE.lerp(_col(), 0.4), 1.2)
		Vfx.shockwave(p, Vector3.UP, _col(), 0.6)
		(n as Node3D).queue_free()
	return true


func _mark_pos(e: Node3D) -> Vector3:
	return Proj.aim_of(e) + Vector3.UP * (1.25 + minf(Proj.body_r(e), 2.0) * 0.6)


func _marks_tick(dt: float) -> void:
	for id: Variant in _marks.keys():
		var m: Dictionary = _marks[id]
		m["t"] = float(m["t"]) - dt
		var e: Variant = (m["wr"] as WeakRef).get_ref()
		var n: Variant = m.get("node")
		if e == null or not is_instance_valid(e) or not Proj.alive(e as Node3D) or float(m["t"]) <= 0.0:
			if is_instance_valid(n):
				(n as Node3D).queue_free()
			_marks.erase(id)
			continue
		if is_instance_valid(n):
			var nn := n as Node3D
			nn.global_position = _mark_pos(e as Node3D)
			# 最后一秒一闪一闪（快没了）
			nn.visible = float(m["t"]) > 1.0 or fmod(float(m["t"]), 0.2) > 0.08


func _marks_clear() -> void:
	for id: Variant in _marks.keys():
		var n: Variant = (_marks[id] as Dictionary).get("node")
		if is_instance_valid(n):
			(n as Node3D).queue_free()
	_marks.clear()


func marks_n() -> int:
	return _marks.size()


func marked(e: Variant) -> bool:
	return _marked(e)


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or attack_locked():
		return false      # 起架 0.5 秒内：技能键进缓冲，不取消架势
	var air := player.air
	match i:
		0:
			if aw:
				return air.kit_move("fz_ae", air.pick_target(), false, true)
			if _fx_on:
				return air.kit_move("fz_e_sky", air.pick_target(), false, true)
			var ok := air.kit_move("fz_e", air.pick_target(), false, true)
			if ok:
				_e_begin()
			return ok
		1:
			return air.kit_move("fz_az" if aw else "fz_z", _z_target(), true, false)
		2:
			return _stance_begin("bell" if aw else "q")
		3:
			if aw:
				return air.kit_move("fz_ar", air.pick_target(), false, true)
			if _fx_on:
				return air.kit_move("fz_r_end", null, false, true)
			return air.kit_move("fz_r", null, false, true)
	return false


func release(i: int) -> void:
	if i == 0 and _e_on and _e_rel < 0.0:
		_e_rel = float(player.air._t)


# ---------- 吃下去 / 散去 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	stat["eat"] = int(stat["eat"]) + 1
	_reset_state()
	var c := player.center()
	player.air.kit_move("fz_eat", null, false, false)
	QiFx.wave(c - Vector3.UP * 0.8, 5.5, BRONZE, 0.3, true, 0.05)
	Vfx.cast_charge(c, Color.WHITE.lerp(BRONZE, 0.4), 0.28)
	Sfx.play("fist_charge", -5.0, 1.1)
	# 第二版：一吃就长出金刚臂铠 / 念珠 / 莲花（化龙的半龙外形同一个位置）
	FzBody.attach(player.hero, _look_aw())


func _reset_state() -> void:
	_e_on = false
	_e_rel = -1.0
	_grab = {}
	_palms.clear()
	_marks_clear()
	_rulai_done = true
	_aw_look = false


func on_fruit_end() -> void:
	super.on_fruit_end()
	var c := player.center()
	var look_aw := _aw_look or _look_aw()
	if _stance != "":
		_stance_end(false, "end")
	_fx_end_now(0.4)
	_glyph_drop()
	_fcam_release()
	_reset_state()
	var b := _fzb()
	if b != null:
		b.call("detach", 0.35)
	if _valid(_arm_n) and int(_arm_n.call("state")) < 2:
		_arm_n.call("whiff")
	_arm_n = null
	if _valid(_mand):
		_mand.call("finish", false)
	_mand = null
	if _rulai != null and is_instance_valid(_rulai):
		var why := str(player.fruit.get("last_end")) if player.fruit != null else ""
		if why != "finisher" and why != "time":
			_rulai.queue_free()      # 陨落 / 换英雄 / 复位：天上那一掌直接收
	_rulai = null
	_end_fx(c, look_aw)
	HeroFx.send(player, FX_END, c, Vector3.UP, 1000.0 if look_aw else 0.0)
	Sfx.play("ice_shatter", -9.0, 0.9)


static func _end_fx(c: Vector3, aw := false) -> void:
	var col := _pal_col(aw)
	Vfx.line_sparks(c, Vector3.UP, Color.WHITE.lerp(col, 0.5), 8 if Vfx.lite else 16, 6.0, 70.0, 0.5)
	QiFx.wave(c - Vector3.UP * 0.6, 3.5, col, 0.4, false, 0.03)
	CgFx.needles(c, Vector3.UP, 1, FzFx.pal(aw)["fx"], aw, 2.6, 0.5, 0.08, 18)


## 吃下去那一下（本机 / 联机共用）：脚下一圈曼荼罗开出来又收掉 + 立着的空间波动 + 往上窜的金针
static func _bloom_fx(c: Vector3, aw: bool) -> void:
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	var g := Vector3(c.x, FzFx.floor_at(c), c.z)
	if c.y - g.y > 6.0:
		g = c - Vector3.UP * 1.0
	var m := FzFx.fx_mat(1, aw, 1.0)
	m.set_shader_parameter("reveal", 0.0)
	m.set_shader_parameter("fill", 0.15)
	m.render_priority = -2
	var mi := FzFx.ground_decal(g, 4.2, m)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("reveal", v), 0.0, 1.0, 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.35)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("alpha", v), 1.0, 0.0, 0.5)
	tw.tween_callback(mi.queue_free)
	CgFx.ring_warp(g + Vector3.UP * 0.6, Vector3.UP, 4.5, p["fx"], 0.45, 0.05)
	CgFx.needles(g + Vector3.UP * 0.3, Vector3.UP, 2, p["fx"], aw, 4.2, 0.45, 0.1, 22)


## 传承登场演出（inherit_cine 调；cine = 正面特写节点，没演时 null）：法相在人身后一现即隐
func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	# 第二版：臂铠 / 念珠已经在 on_fruit_begin 长出来了（特写里看得见它们一件件弹出来）；这里补脚下一圈曼荼罗开花 + 念珠往外一炸
	var c := player.center()
	_bloom_fx(c, _look_aw())
	_beads("burst")
	QiFx.wave(Vector3(c.x, maxf(floor_y(c), c.y - 3.0), c.z), 7.0, BRONZE, 0.6, false, 0.04)
	Sfx.play("awaken", -6.0, 0.8)


# ---------- 觉醒（传承中）----------

func _layer_awaken() -> void:
	if not _fruit_on():
		return
	_aw_look = _look_aw()
	if _fx != null and is_instance_valid(_fx):
		_fx.call("set_aw", _aw_look)
	var b := _fzb()
	if b != null:
		b.call("set_aw", _aw_look)


func _layer_awake_end() -> void:
	_aw_look = false
	if _fx != null and is_instance_valid(_fx):
		_fx.call("set_aw", false)
	var b := _fzb()
	if b != null:
		b.call("set_aw", false)


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	_clock += dt
	_marks_tick(dt)
	_palms_tick()
	if not _fruit_on():
		_fcam_release()
		return
	var air := player.air
	_fcam_tick(dt)
	# E：蓄力中松手 / 蓄满
	if _beads_t > 0.0:
		_beads_t -= dt
		if _beads_t <= 0.0 and not _fx_on and _stance == "":
			_beads("orbit")
	if _e_on:
		if air.state != air.A.ATTACK or str(air.move_id) != "fz_e" or bool(air._hit_done):
			_e_on = false
			_glyph_drop()
		else:
			if _e_input and _e_rel < 0.0 and not Input.is_action_pressed(str(Player.SKILL_ACTIONS[0])):
				_e_rel = float(air._t)
			var held := float(air._t)
			if _e_rel >= 0.0 and held >= E_MIN:
				_e_k = clampf((_e_rel - E_MIN) / (E_FULL - E_MIN), 0.0, 1.0)
				air._t = float(air._atk["hit"])      # 松手：这一帧就推出去（招式的判定点前移）
			_glyph_tick(clampf((held - 0.05) / (E_FULL - 0.05), 0.0, 1.0))
			if held >= E_FULL - 0.12 and not _e_cue:
				_e_cue = true
				Vfx.glint(player.air.rig.hand_pos(), Color.WHITE.lerp(_col(), 0.3), 1.4)      # 快蓄满：手上一亮（给对面读招）
				Sfx.play("fist_charge", -6.0, 1.5)
			player.hero.set_glow(clampf(held / E_FULL, 0.0, 1.0) * 0.2, _col())
	# 架势
	if _stance != "":
		_st_t += dt
		if air.state != air.A.GUARD:
			_stance_end(false, "cut")      # 被抓 / 闪现 / 出手：架势散了
		elif _st_t >= _st_dur:
			_stance_end(true, "time")
	# 法相
	if _fx_on:
		_fx_age += dt
		_fx_t -= dt
		if _fx_age >= FX_MIN_T:
			cds[3] = 0.0      # 法相中：R = 收法相，随时能按
		else:
			cds[3] = maxf(cds[3], FX_MIN_T - _fx_age)
		if _fx_t <= 0.0 and not (air.state == air.A.ATTACK and str(air.move_id) == "fz_r_end"):
			_fx_end_now(0.5)
		_wave_t -= dt
		if _wave_t <= 0.0 and player.st == Player.St.AIR:
			_wave_t = 2.2
			QiFx.wave(player.center() - Vector3.UP * 0.7, 3.2, _col(), 1.1, false, 0.02)


# ---------- 法相中的镜头 ----------

## 法相中镜头慢慢往后、往上拉一点（不切、不接管：cine_k ≤ 0.6，0.5 秒拉过去、0.6 秒回来；抖动 / 视野冲击照样叠在上面），
## 视线略偏左（法相站在人身后偏左）：法相整个上半身进画，人在画面中间偏右下。觉醒 / 登场演出的镜头在用时让开
func _fcam_tick(dt: float) -> void:
	var cam := _cam()
	if cam == null:
		return
	var busy := false
	for n: Node in player.get_children():
		if n.get_script() == AwakenCineS:
			busy = true
			break
	if busy or InheritCine.node_of(player) != null or (not _fcam_own and float(cam.get("cine_k")) > 0.001):
		if _fcam_own:
			_fcam_release()
		_fcam_k = 0.0
		return
	var want := 1.0 if _fx_on and _fx != null and is_instance_valid(_fx) else 0.0
	_fcam_k = move_toward(_fcam_k, want, dt / (0.5 if want > 0.0 else 0.6))
	if _fcam_k <= 0.0:
		_fcam_release()
		return
	var b: Basis = cam.call("view_basis")
	var eye: Vector3 = cam.get("_eye")
	var c := player.center()
	var fw := -b.z
	fw.y = 0.0
	fw = fw.normalized() if fw.length_squared() > 1e-4 else _flat(player.air._fwd())
	# 第二版：法相是 10.5 米的红火金刚、站在人左前方 —— 机位往后上拉一点、视线往左偏，整尊连头带项链进画；拉的路上有墙就停在墙前
	var e2 := eye - fw * 3.2 + Vector3.UP * 2.0 + b.x * 0.8
	var look := c + Vector3.UP * 3.8 + fw * 4.0 - b.x * 2.6
	var w3 := player.get_world_3d()
	if w3 != null:
		var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 1.2, e2)
		q.exclude = [player.get_rid()]
		var hit := w3.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			e2 = (c + Vector3.UP * 1.2).lerp(hit["position"] as Vector3, 0.85)
	var f := look - e2
	if f.length_squared() < 1.0:
		return
	cam.set("cine_xf", Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), e2))
	cam.set("cine_fov", float(cam.get("_fov")) + 6.0)
	var e := _fcam_k * _fcam_k * (3.0 - 2.0 * _fcam_k)
	cam.set("cine_k", e * 0.6)
	_fcam_own = true
	stat_cam["max_k"] = maxf(float(stat_cam["max_k"]), e * 0.6)


func _fcam_release() -> void:
	if _fcam_own and player != null and player.cam != null:
		player.cam.cine_k = 0.0
	_fcam_own = false
	_fcam_k = 0.0


# ---------- 画面标签（招式的 start / hit）----------

func _layer_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	var air := player.air
	var c := player.center()
	var fwd: Vector3 = air._fwd()
	var aw := move_aw(id)
	var col := pal_col(aw)
	var cam := _cam()
	var hit := bool(data.get("hit", false))
	if phase == "start":
		match tag:
			"palm":
				Vfx.cast_charge(air.rig.hand_pos(), Color.WHITE.lerp(col, 0.5), 0.3)
				QiFx.wave(c - Vector3.UP * 0.6, 3.0, col, 0.3, true, 0.03)
			"grab", "agrab":
				Vfx.body_ghost(player.visual, Color.WHITE.lerp(col, 0.3), 0.45, 0.22)
				Vfx.dash_start(c, fwd, col, 1.0 if tag == "grab" else 1.25)
				cam.kick_rush(0.35)
				Sfx.play("dodge", -4.0, 0.8)
				_arm_begin(tag == "agrab", float(data.get("hit_t", 0.22)))      # 第二版：身后撕开裂口、金刚臂伸出去抓
			"slam", "aslam", "aslam_big":
				Sfx.play("swing_heavy", -5.0, 0.75)
			"faxiang":
				Vfx.cast_charge(c + Vector3.UP * 0.6, Color.WHITE.lerp(col, 0.4), 0.35)
				QiFx.wave(c - Vector3.UP * 0.8, 6.0, col, 0.35, true, 0.04)
				Sfx.play("fist_charge", -4.0, 0.8)
			"fx_end", "sky":
				if _fx != null and is_instance_valid(_fx):
					_fx.call("strike", 0.55)
				Sfx.play("swing_heavy", -4.0, 0.7)
			"fz_m1":
				if _fx != null and is_instance_valid(_fx):
					_fx.call("strike", 0.34)
			"qianshou":
				_hands_fx(c, fwd, col)
				HeroFx.send(player, FX_HANDS, c, fwd, 1000.0 if aw else 0.0)
				Sfx.play("fist_charge", -4.0, 1.2)
			"rulai":
				Vfx.cast_charge(air.rig.hand_pos(), Color.WHITE.lerp(CHIJIN, 0.4), 0.4)
				QiFx.wave(c - Vector3.UP * 0.8, 9.0, CHIJIN, 0.4, true, 0.05)
			"awk":
				QiFx.wave(c - Vector3.UP * 0.9, 7.0, CHIJIN, 0.3, true, 0.03)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			var cc := player.center()
			_burst_fx(cc, _look_aw())
			HeroFx.send(player, FX_EAT, cc, Vector3.UP, 1000.0 if _look_aw() else 0.0)
			cam.fov_punch(5.0)
			cam.add_trauma(0.25)
			Sfx.play("awaken", -6.0, 0.9)
		"awk":
			_burst_fx(c, true)
			cam.push_in(0.2)
		"grab", "agrab":
			_grab_catch(tag == "agrab")
		"slam", "aslam", "aslam_big":
			_grab_slam(tag, id)
		"faxiang":
			_fx_begin()
		"fx_end":
			_fx_slam()
		"fz_m1":
			_m1_hit(id, data)


## 吃下去 / 觉醒开场：合十推开的那一下
static func _burst_fx(c: Vector3, aw: bool) -> void:
	var col := _pal_col(aw)
	QiFx.wave(c - Vector3.UP * 0.8, 5.0, col, 0.5, false, 0.04)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(col, 0.4), 1.4)
	Vfx.glint(c, Color.WHITE.lerp(col, 0.3), 1.4)
	Vfx.line_sparks(c, Vector3.UP, Color.WHITE.lerp(col, 0.5), 8 if Vfx.lite else 16, 14.0, 55.0, 0.4)


# ---------- E 佛光掌 ----------

## 第二版：蓄力 = 身后右上方撑开的那只金刚巨掌随蓄力长大（5 → 7.5 米），快蓄满时掌印一闪一闪、蓄满裂地 + 空间撕裂（给对面读招）
func _glyph_tick(k: float) -> void:
	if _valid(_palm_n):
		_palm_n.call("set_charge", k)
		if k > 0.85:
			FzFx.palm_pulse(_palm_n.get("_palm") as Node3D, 0.25 + 0.25 * sin(_clock * 30.0), 0.0)


## 蓄力被打断（没推出去）：巨掌散掉、念珠回来
func _glyph_drop() -> void:
	if _valid(_palm_n) and int(_palm_n.call("state")) == 0:
		_palm_n.call("cancel")
	_palm_n = null
	_beads("orbit")


func _e_begin() -> void:
	_e_on = true
	_e_rel = -1.0
	_e_k = 1.0
	_e_cue = false
	_e_input = Input.is_action_pressed(str(Player.SKILL_ACTIONS[0]))
	# 第二版：念珠飞进掌心，身后右上方凭空撑开一只金刚巨掌
	if _valid(_palm_n):
		_palm_n.call("cancel")
	var n: Node3D = FzPalm.new()
	n.set("aw", false)
	n.set("kit", self)
	n.set("local", true)
	n.set("w", PALM_W)
	n.set("anchor", _palm_anchor)
	Vfx.root.add_child(n)
	_palm_n = n
	var b := _fzb()
	if b != null:
		b.call("beads_to", Callable(b, "hand_pos").bind(true))
	_beads_t = 0.0


## 蓄力时巨掌撑在哪：人右侧稍后（掌心朝前、指尖朝上、下沿贴着地；从身后的镜头看在人右边，不挡住前面的目标）。返回的 origin = 巨掌下沿那一点
func _palm_anchor() -> Variant:
	if player == null or not is_instance_valid(player):
		return null
	var d := _flat(aim_dir(player.air.target if player.air._alive(player.air.target) else null))
	var right := d.cross(Vector3.UP).normalized()
	var c := player.center()
	var gy := floor_y(c)
	var base := Vector3(c.x, gy, c.z) if c.y - gy < 4.0 else c - Vector3.UP * 1.6
	return Transform3D(FzFx.push_basis(d), base + right * 2.4 - d * 0.2)


func _layer_proj(kind: String, _move_id: String, t: Node3D) -> void:
	match kind:
		"palm":
			var k := _e_k if _e_rel >= 0.0 else 1.0
			_e_on = false
			player.hero.set_glow(0.0, _col())
			if _e_rel >= 0.0:
				player.air.rig.play("fz_e_push")
			_fire_palm(t, k)
		"sky":
			_sky_palm(t)
		"qianshou":
			_qianshou(t)
		"rulai":
			_rulai_begin(t)
		_:
			pass


## 推出一掌（k = 蓄力档 0 … 1）
func _fire_palm(t: Node3D, k: float) -> void:
	var full := k >= 0.95
	var w := lerpf(PALM_W, PALM_W_FULL, k)
	var dmg := lerpf(PALM_DMG, PALM_DMG_FULL, k)
	var d := aim_dir(t)
	var o := player.center() + _flat(d) * 0.9
	stat["palm"] = int(stat["palm"]) + 1
	stat["palm_k"] = k
	var info := {"dmg": units(dmg), "kb": 18.0 if full else 9.0, "stun": 0.6 if full else 0.5, "pstun": 0.5, "heavy": full, "brk": full,
		"ranged": true, "launch": "fwd" if full else "", "dir": d}
	# 第二版：蓄力时撑在身后的那只巨掌推出去（没有就当场撑一只）
	var n := _palm_n if _valid(_palm_n) else null
	_palm_n = null
	if n != null:
		n.call("set_charge", k)
		n.set("w", w)
	_palm_launch(o, d, w, PALM_RANGE, info, false, n)
	_beads("burst", 0.3)
	var b := _fzb()
	if b != null:
		b.call("fist_flare", 1.0)
	var cam := _cam()
	cam.fov_punch(5.0 + 5.0 * k)
	cam.add_trauma(0.22 + 0.25 * k)
	cam.kick_rush(0.4 + 0.3 * k)
	Combat.hitstop(0.04 + 0.04 * k)
	player.air._warp(o + d * 3.0, 1.0 + 0.8 * k)
	Sfx.play("punch_heavy", -3.0, 0.8 - 0.15 * k)
	Sfx.play("whoosh_fist", -4.0, 0.55)
	if k > 0.95:
		Sfx.play("fist_boom", -4.0, 0.6)


## 大手印飞出去：画面（fz_palm.gd 节点，n = 蓄力时撑着的那只；没有就新建）+ 判定（_palms_tick 按 PALM_SPD 的时间表扫）
func _palm_launch(o: Vector3, d: Vector3, w: float, length: float, info: Dictionary, aw: bool, n: Node3D = null, small := false, from := Vector3.INF) -> void:
	if n == null and HeroFx.ok():
		n = FzPalm.new()
		n.set("aw", aw)
		n.set("kit", self)
		n.set("local", true)
		n.set("w", w)
		n.set("small", small)
		n.set("height", (3.2 if w < 1.6 else 4.2) if small else lerpf(FzPalm.H0, FzPalm.H1, clampf((w - PALM_W) / (PALM_W_FULL - PALM_W), 0.0, 1.0)))
		n.position = from if from != Vector3.INF else o
		Vfx.root.add_child(n)
	if n != null:
		n.set("length", length)
		n.set("speed", PALM_SPD)
		n.call("launch", o, d)
	_palms.append({"o": o, "d": d.normalized(), "len": length, "w": w, "t0": _clock, "dist": 0.0, "info": info, "hit": [], "gen": _gen, "aw": aw,
		"node": weakref(n) if n != null else null})
	HeroFx.send(player, FX_PALM, o, d, w + (1000.0 if aw else 0.0))


func _palms_tick() -> void:
	if _palms.is_empty():
		return
	var tgs := Proj.targets(player.get_tree())
	for i in range(_palms.size() - 1, -1, -1):
		var p: Dictionary = _palms[i]
		if int(p["gen"]) != _gen:
			_palms.remove_at(i)
			continue
		var prev := float(p["dist"])
		var dist := minf((_clock - float(p["t0"])) * PALM_SPD, float(p["len"]))
		p["dist"] = dist
		var o: Vector3 = p["o"]
		var d: Vector3 = p["d"]
		var w := float(p["w"])
		var done: Array = p["hit"]
		for e in tgs:
			if done.has(e) or not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var br := Proj.body_r(e)
			var along := (ec - o).dot(d)
			if along < prev - 1.5 or along > dist + br:
				continue
			if ((ec - o) - d * along).length() > w + br:
				continue
			done.append(e)
			var one: Dictionary = (p["info"] as Dictionary).duplicate()
			one["contact"] = ec - d * minf(br, 0.8)
			var res := _hit_one(e, one)
			if res >= 0:
				stat["palm_hits"] = int(stat["palm_hits"]) + 1
				if bool(p["aw"]):
					stat["ae_hits"] = int(stat["ae_hits"]) + 1
				_mark(e)
				var cp: Vector3 = one["contact"]
				var hv := bool(one.get("heavy", false))
				# 第二版：第一个被打中的人贴在巨掌上往后推一小段再炸开（fz_palm.pin）；后面再扫到的只放命中那一下
				var nw: Variant = p.get("node")
				var pn: Variant = (nw as WeakRef).get_ref() if nw is WeakRef else null
				if pn != null and is_instance_valid(pn) and not p.has("pinned"):
					p["pinned"] = true
					(pn as Node).call("pin", e)
				else:
					FzPalm.burst_fx(cp, d, 3.0, bool(p["aw"]), false)
				HeroFx.send(player, FX_PALM_HIT, cp, d, w + (1000.0 if bool(p["aw"]) else 0.0))
				_cam().add_trauma(0.12 if not hv else 0.22)
				Combat.hitstop(0.04 if not hv else 0.07)
				Sfx.play("punch_heavy", -2.0, 0.9)
		if dist >= float(p["len"]):
			_palms.remove_at(i)


## 方块搭的青铜掌：掌心朝 -Z，四指朝 +Y，一个单位约一米宽
static func palm_mesh() -> ArrayMesh:
	var c := HeroFx._cached("fz_palm")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	HeroFx.add_box(st, Vector3(0.0, -0.1, 0.0), Vector3(0.92, 0.9, 0.2), Basis.IDENTITY, Color(0.92, 0.92, 0.92))      # 掌
	for i in 4:
		var fx := -0.33 + 0.22 * float(i)
		var fh := 0.62 if i == 1 or i == 2 else 0.5
		HeroFx.add_box(st, Vector3(fx, 0.35 + fh * 0.5, 0.0), Vector3(0.17, fh, 0.17))      # 四指
	HeroFx.add_box(st, Vector3(0.56, -0.05, 0.0), Vector3(0.36, 0.16, 0.16), Basis(Vector3.BACK, 0.5))      # 拇指
	HeroFx.add_box(st, Vector3(0.0, -0.66, 0.0), Vector3(0.6, 0.28, 0.22), Basis.IDENTITY, Color(0.78, 0.78, 0.78))      # 腕
	return HeroFx._keep("fz_palm", st.commit())


# ---------- 掌印的公共画面（本机和联机共用，都是静态的）----------

static func _unit_quad() -> Mesh:
	var c: Variant = Vfx.root.get_meta("fz_quad") if Vfx.root.has_meta("fz_quad") else null
	if c is Mesh:
		return c as Mesh
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	Vfx.root.set_meta("fz_quad", q)
	return q


## 掌印材质（每个节点一份：各自淡出）
static func _print_mat(col: Color, a := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_PALM
	m.set_shader_parameter("mask", PALM_MASK)
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("hi", Color(1.0, 0.9, 0.62).lerp(col, 0.15))
	m.set_shader_parameter("dark", DARK)
	m.set_shader_parameter("alpha", a)
	m.render_priority = 3
	return m


## 一枚掌印方片（掌宽 width 米），挂 Vfx.root；basis 由调用方给（x 右、y 指尖、z 方片的正面）
static func _print_node(width: float, col: Color, bs: Basis, pos: Vector3, a := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_quad()
	mi.material_override = _print_mat(col, a)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(bs.orthonormalized().scaled(Vector3.ONE * width * PRINT_K), pos)
	return mi


## 推出去的掌：方片正对飞的方向（从身后的镜头看是一枚立着的掌印，指尖朝上）
static func _push_basis(d: Vector3) -> Basis:
	var dd := d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	var right := dd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var up := right.cross(dd).normalized()
	return Basis(right, up, -dd)


## 掌印方片按方块巨掌的手性（x 取反；方片两面都画，镜像不影响）
static func _push_print_basis(d: Vector3) -> Basis:
	var b := _push_basis(d)
	return Basis(-b.x, b.y, b.z)


## 贴地的掌印：指尖朝 f
static func _ground_basis(f: Vector3) -> Basis:
	var ff := _flat(f)
	var right := ff.cross(Vector3.UP).normalized()
	return Basis(-right, ff, Vector3.UP)      # x 取反：和 _rp_down_basis 那只方块巨掌的拇指同一侧


static func _fade_print(mi: MeshInstance3D, dur: float, delay := 0.0, grow := 1.0) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	var m := mi.material_override as ShaderMaterial
	var tw := mi.create_tween()
	tw.tween_interval(maxf(delay, 0.001))
	tw.tween_method(func(v: float) -> void:
		if m != null:
			m.set_shader_parameter("alpha", v), float(m.get_shader_parameter("alpha")), 0.0, dur)
	if grow != 1.0:
		tw.parallel().tween_property(mi, "scale", mi.scale * grow, dur).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)


## 工作者 B 的方块巨掌（rulai_palm.palm_mesh：掌心朝 -y、指尖朝 +z、宽约 10.5 米）；载不进来就用自己的小方块掌
static func _rp_mesh() -> Mesh:
	if ResourceLoader.exists(RULAI_PATH):
		var s: Variant = load(RULAI_PATH)
		if s is GDScript and (s as GDScript).has_method("palm_mesh"):
			var m: Variant = (s as GDScript).call("palm_mesh")
			if m is Mesh:
				return m as Mesh
	return palm_mesh()


## 方块巨掌立着往前推（掌心朝 d、指尖朝上）
static func _rp_push_basis(d: Vector3) -> Basis:
	var b := _push_basis(d)
	return Basis(-b.x, b.z, b.y)      # x = −右、y = −d（掌心在 −y 一面 → 朝 d）、z = 上（指尖）


## 方块巨掌掌心朝下拍（指尖朝 f）
static func _rp_down_basis(f: Vector3) -> Basis:
	var ff := _flat(f)
	var right := ff.cross(Vector3.UP).normalized()
	return Basis(-right, Vector3.UP, ff)


static func _rp_node(width: float, col: Color, bs: Basis, pos: Vector3, a := 0.55) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _rp_mesh()
	var bm := HeroFx.block_mat(Color(1.0, 0.92, 0.72).lerp(col, 0.7), a)
	bm.next_pass = HeroFx.outline_mat(Color(DARK.r, DARK.g, DARK.b), minf(a + 0.2, 0.85), 0.12)
	mi.material_override = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(bs.orthonormalized().scaled(Vector3.ONE * width / RP_W), pos)
	return mi


## 一枚掌印从 o 沿 d 飞 length 米：立着的掌印方片（经文 + 卍）+ 后面半透的方块掌 + 一路留下几张淡掉的残影 + 掌风波纹
static func _palm_fly(o: Vector3, d: Vector3, w: float, length: float, col: Color) -> void:
	if not HeroFx.ok():
		return
	var dd := d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	var dur := length / PALM_SPD
	var root := Node3D.new()
	Vfx.root.add_child(root)
	root.global_position = o
	var pb := _push_print_basis(dd)
	var pr := _print_node(w * 2.0, col, pb, o)
	pr.reparent(root)
	var blk := _rp_node(w * 1.7, col, _rp_push_basis(dd), o - dd * 0.35, 0.5)
	blk.reparent(root)
	root.scale = Vector3.ONE * 0.35
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "global_position", o + dd * length, dur)
	tw.tween_property(root, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var t3 := root.create_tween()
	t3.tween_interval(dur)
	t3.tween_property(root, "scale", Vector3.ONE * 1.25, 0.16)
	t3.parallel().tween_method(func(v: float) -> void:
		if is_instance_valid(pr):
			(pr.material_override as ShaderMaterial).set_shader_parameter("alpha", v)
		if is_instance_valid(blk):
			(blk.material_override as StandardMaterial3D).albedo_color.a = v * 0.5
			((blk.material_override as StandardMaterial3D).next_pass as StandardMaterial3D).albedo_color.a = v * 0.7, 1.0, 0.0, 0.16)
	t3.tween_callback(root.queue_free)
	# 残影：一路留下几张淡掉的掌印
	var n := 3 if Vfx.lite else 5
	for i in n:
		var u := (float(i) + 0.6) / float(n + 1)
		var at := o + dd * length * u
		var t2 := Vfx.root.create_tween()
		t2.tween_interval(dur * u)
		t2.tween_callback(func() -> void:
			if not HeroFx.ok():
				return
			var gh := _print_node(w * 2.0, col, pb, at - dd * 0.8, 0.4)
			_fade_print(gh, 0.2, 0.0, 1.15)
			if i % 2 == 0:
				Vfx.shockwave(at, dd, col, 0.6 + w * 0.3))


## 掌印打中：一枚掌印在接触点按下去、涨开淡掉 + 冲击环 + 空间波纹 + 碎屑
static func _palm_splash(p: Vector3, d: Vector3, w: float, col: Color, heavy := false) -> void:
	if not HeroFx.ok():
		return
	var dd := d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	var pr := _print_node(w * 1.6, col, _push_print_basis(dd), p - dd * 0.4, 1.0)
	(pr.material_override as ShaderMaterial).set_shader_parameter("glow", 1.0)
	_fade_print(pr, 0.26, 0.04, 1.6)
	Vfx.shockwave(p, dd, Color(1.0, 0.9, 0.62).lerp(col, 0.3), 1.0 + w * 0.35 + (0.5 if heavy else 0.0))
	Vfx.space_ring(p, 0.9 + w * 0.5, col, 0.3, 0.035 if heavy else 0.025)
	Vfx.debris(p, -dd + Vector3.UP * 0.4, [col, DARK, Color(1.0, 0.85, 0.5)], 6 if Vfx.lite else 10, 6.0, 0.8)
	Vfx.impact(p, dd.cross(Vector3.UP), col, 2 if heavy else 1, 1.0)


## 贴地的掌印（天降掌 / 镇地 / 如来简易版落下的地方）：hold 秒后淡掉
static func _ground_print(g: Vector3, f: Vector3, width: float, col: Color, hold := 0.9) -> void:
	if not HeroFx.ok():
		return
	var pr := _print_node(width, col, _ground_basis(f), g + Vector3.UP * 0.07, 1.0)
	var m := pr.material_override as ShaderMaterial
	m.set_shader_parameter("halo", 0.35)
	m.set_shader_parameter("glow", 0.8)
	var tw := pr.create_tween()
	tw.tween_method(func(v: float) -> void:
		m.set_shader_parameter("glow", v), 0.8, 0.0, 0.4)
	_fade_print(pr, 0.6, hold)


# ---------- Z 金刚伏魔 ----------

## 抓谁：锁着的那个够得着（有佛印的远一些）就抓它；否则最近的有佛印的；再否则 10 米内的。都没有 = 朝前扑空（被惩罚）
func _z_target() -> Node3D:
	var bonus := Z_FX_BONUS if _fx_on else 0.0
	var c := player.center()
	var t: Node3D = player.air.pick_target()
	if t != null and Proj.alive(t):
		var d := Proj.aim_of(t).distance_to(c) - Proj.body_r(t)
		if d <= minf(Z_R + bonus, Z_MAX) + 1.5 or (_marked(t) and d <= minf(Z_R_MARK + bonus, Z_MAX) + 1.5):
			return t
	var best: Node3D = null
	var bd := INF
	for id: Variant in _marks.keys():
		var e: Variant = ((_marks[id] as Dictionary)["wr"] as WeakRef).get_ref()
		if e == null or not is_instance_valid(e) or not Proj.alive(e as Node3D):
			continue
		var de := Proj.aim_of(e as Node3D).distance_to(c) - Proj.body_r(e as Node3D)
		if de <= minf(Z_R_MARK + bonus, Z_MAX) + 1.5 and de < bd:
			bd = de
			best = e as Node3D
	if best != null:
		return best
	return near_target(minf(Z_R + bonus, Z_MAX))


## 金刚臂的裂口在哪：人右上方三米开外（从身后的镜头看在画面右上，胳膊斜着横穿画面伸向目标）；法相中从法相的手伸出来。
## （第二轮截图：裂口放在人身后上方时正好在镜头和人之间，一块黑的糊满了整个屏幕；第三轮放在人右肩边上：胳膊顺着镜头往前伸，只看得见一截断面）
func _tear_pos() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var c := player.center()
	var f := _flat(player.air._fwd())
	var right := f.cross(Vector3.UP).normalized()
	if _fx_on and _valid(_fx):
		return _fx.call("hand_pos")
	return c - f * 0.4 + Vector3.UP * 2.8 + right * 3.4


## Z 起手（招式 start）：身后撕开裂口、金刚臂往目标伸（reach 秒后到 = 招式的判定点）；念珠收起来（串成这条胳膊）
func _arm_begin(aw: bool, reach: float) -> void:
	if not HeroFx.ok():
		return
	if _valid(_arm_n) and int(_arm_n.call("state")) < 2:
		_arm_n.call("whiff")
	var air := player.air
	var c := player.center()
	var tv: Variant = air.target
	var t: Node3D = (tv as Node3D) if is_instance_valid(tv) and Proj.alive(tv as Node3D) else null
	var root := _tear_pos()
	var aim := Proj.aim_of(t) if t != null else c + _flat(air._fwd()) * Z_R
	var n: Node3D = FzArm.new()
	n.set("root_pos", root)
	n.set("root_fn", _tear_pos)      # 裂口跟着人走（人瞬身扑过去，胳膊越收越短；不留在原地 —— 第一轮截图里留在原地的裂口跑到了镜头后面，胳膊从镜头上方横穿过去）
	n.set("target", t)
	n.set("aim", aim)
	n.set("aw", aw)
	n.set("reach_t", maxf(reach * 0.5, 0.1))      # 手比人先到（人还在扑的那半截，看得见一整条胳膊）
	n.set("local", true)
	n.set("hand_h", 4.6 if aw else 4.0)      # 2026-11-30 复审：3.0 的手在手机上被人和伤害数字挡掉，拳不显眼（远端同改）
	Vfx.root.add_child(n)
	_arm_n = n
	_beads("hide", 1.8)
	HeroFx.send(player, FX_ARM, root, (aim - root).normalized(), root.distance_to(aim) + (1000.0 if aw else 0.0))


## 投技记号：pstun 的第三位小数改成 7（联机包里带得过去）
static func grab_pstun(p: float) -> float:
	return clampf(snappedf(p, 0.01), 0.2, 1.39) + GRAB_TAG


static func is_grab(info: Dictionary) -> bool:
	if bool(info.get("grab", false)):
		return true
	var ps := float(info.get("pstun", 0.0))
	return ps > 0.0 and absf(fposmod(ps * 1000.0, 10.0) - GRAB_TAG * 1000.0) < 0.5


## 目标在判定这一刻闪开了没有：正在闪现 / 冲刺（is_dashing）、远端木偶这一下的速度快得像闪现、刚瞬身进了保护（protected）。
## 被打飞的不算（飞得快是被打的）
static func _dodging(t: Node3D) -> bool:
	if t.has_method("is_launched") and bool(t.call("is_launched")):
		return false
	if t.has_method("protected") and bool(t.call("protected")):
		return true
	if t.has_method("is_dashing") and bool(t.call("is_dashing")):
		return true
	var v: Variant = t.get("_vel")
	if v is Vector3 and (v as Vector3).length() > 30.0:
		return true
	return bool(t.get_meta("fz_dodge", false))      # 自检用：木桩「闪开了」


## 抓的那一下（fz_z / fz_az 的判定点）：够得着、没在保护 / 无敌里 = 抓住（投技：brk + grab，护体挡不住）；否则抓空、收招加罚
func _grab_catch(aw: bool) -> void:
	var air := player.air
	stat["grab"] = int(stat["grab"]) + 1
	_grab = {}
	var t: Variant = air.target
	var c := player.center()
	var ok := false
	if is_instance_valid(t) and Proj.alive(t as Node3D):
		var tn := t as Node3D
		var d := Proj.aim_of(tn).distance_to(c) - air._gap(tn)
		if d <= Z_REACH and not _dodging(tn):
			var marked := _consume_mark(tn)
			var dir := _flat(Proj.aim_of(tn) - c, air._fwd())
			var info := {"dmg": units(AZ_CATCH if aw else Z_CATCH), "dir": dir, "kb": 0.5, "stun": 1.1, "pstun": grab_pstun(1.1), "heavy": false,
				"brk": true, "grab": true}
			info["contact"] = Proj.aim_of(tn) - dir * minf(Proj.body_r(tn), 0.6)
			var res := _hit_one(tn, info)
			if res >= 0:
				ok = true
				_grab = {"wr": weakref(tn), "marked": marked, "aw": aw, "n": 0}
				stat["grab_ok"] = int(stat["grab_ok"]) + 1
				var cp: Vector3 = info["contact"]
				_catch_fx(cp, dir, pal_col(aw))
				if _valid(_arm_n):
					_arm_n.call("catch_target", tn)      # 第二版：张开的巨掌换成金刚拳，从头顶揪住人
				HeroFx.send(player, FX_CATCH, cp, dir, 1000.0 if aw else 0.0)
				Combat.hitstop(0.06)
				_cam().add_trauma(0.2)
				Sfx.play("block", -3.0, 0.6)
	if not ok:
		_z_whiff()


## 抓空：这一下连不下去，收招多 Z_WHIFF 秒，期间闪现取消不了（air_melee.can_blink 认 _whiff_pen）
func _z_whiff() -> void:
	var air := player.air
	stat["grab_whiff"] = int(stat["grab_whiff"]) + 1
	air._whiff = true
	air._whiff_lock = true
	air._whiff_pen = Z_WHIFF
	player.melee.combat_event.emit("air_whiff", {})
	Vfx.glint(air.rig.hand_pos(), Color(0.7, 0.7, 0.72), 0.7)
	Sfx.play("whoosh_fist", -6.0, 0.7)
	if _valid(_arm_n):
		_arm_n.call("whiff")      # 第二版：手捏空成拳、整条胳膊碎成念珠掉下去
	_arm_n = null
	_beads_t = 0.7


static func _catch_fx(p: Vector3, dir: Vector3, col: Color) -> void:
	Vfx.impact(p, dir.cross(Vector3.UP), col, 1, 1.0)
	Vfx.space_ring(p, 1.4, col, 0.3, 0.03)
	Vfx.glint(p, Color.WHITE.lerp(col, 0.4), 1.1)


## 有佛印、隔得远：一道金色的手臂虚影从人伸到目标（拽人的画面；人随即瞬身过去）
static func _arm_fx(from: Vector3, to: Vector3, col: Color) -> void:
	if not HeroFx.ok():
		return
	var d := to - from
	var ln := d.length()
	if ln < 1.0:
		return
	var mi := HeroFx.block(HeroFx.cube_mesh(), from + d * 0.5, d / ln, Color.WHITE.lerp(col, 0.6), 1.0, 0.55, true)
	mi.scale = Vector3(0.5, 0.5, 0.1)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.55, 0.55, ln), 0.1).set_ease(Tween.EASE_OUT)
	HeroFx.fade_out(mi, 0.18, 0.1)
	var hand := HeroFx.block(palm_mesh(), to - d / ln * 0.6, d / ln, Color.WHITE.lerp(col, 0.6), 0.9, 0.7, true)
	HeroFx.fade_out(hand, 0.2, 0.12)


## 砸地（fz_z2 / fz_az2 / fz_az3 / fz_az4 的判定点）：抓住了才砸
func _grab_slam(tag: String, _id: String) -> void:
	if _grab.is_empty():
		return
	var t: Variant = (_grab["wr"] as WeakRef).get_ref()
	if t == null or not is_instance_valid(t) or not Proj.alive(t as Node3D):
		_grab = {}
		return
	var tn := t as Node3D
	var aw := bool(_grab["aw"])
	var n := int(_grab["n"])
	var c := player.center()
	if Proj.aim_of(tn).distance_to(c) - player.air._gap(tn) > Z_KEEP or _dodging(tn):
		_grab = {}      # 抓住之后又闪走了 / 被别的打开了：这一摔落空
		stat["slam_miss"] = int(stat.get("slam_miss", 0)) + 1
		return
	var fwd: Vector3 = player.air._fwd()
	var right := fwd.cross(Vector3.UP).normalized()
	var bonus := Z_MARK_BONUS if bool(_grab["marked"]) and n == 0 else 0.0
	var dmg := Z_SLAM + bonus
	var info := {"heavy": true, "brk": true, "grab": true, "launch": "down", "kb": 30.0, "stun": 1.0, "pstun": grab_pstun(1.0)}
	var big := true
	match tag:
		"aslam":
			dmg = float(AZ_SLAM[mini(n, 2)]) + bonus
			var side := -right if n == 0 else right
			info = {"heavy": false, "grab": true, "launch": "", "kb": 6.0, "stun": 0.9, "pstun": grab_pstun(0.9), "dir": (side + Vector3.DOWN * 0.6).normalized()}
			big = false
		"aslam_big":
			dmg = float(AZ_SLAM[2]) + bonus
			info["kb"] = 34.0
	if not info.has("dir"):
		info["dir"] = (fwd * 0.35 + Vector3.DOWN).normalized()
	info["dmg"] = units(dmg)
	var res := _hit_one(tn, info)
	stat["slam"] = int(stat["slam"]) + 1
	if res >= 0:
		stat["slam_hits"] = int(stat["slam_hits"]) + 1
	_grab["n"] = n + 1
	if tag != "aslam":
		_grab = {}
	var tp := Proj.aim_of(tn)
	var gy := floor_y(tp)
	var col := pal_col(aw)
	var g := Vector3(tp.x, gy, tp.z)
	var near_ground := tp.y - gy < 8.0
	var at := g if near_ground else tp
	_slam_fx(at, 1.3 if tag == "aslam_big" else (1.0 if big else 0.6), col, near_ground)
	if tag != "aslam" and _valid(_arm_n):
		_arm_n.call("slam", at)      # 第二版：金刚拳带着人往地上一掼，随后缩回裂口
		_arm_n = null
		_beads_t = 0.6
	HeroFx.send(player, FX_SLAM, at, Vector3.UP, (1.3 if tag == "aslam_big" else (1.0 if big else 0.6)) + (1000.0 if aw else 0.0))
	if near_ground and big:
		var gen := _gen
		var tw := player.create_tween()
		tw.tween_interval(clampf((tp.y - gy) / 30.0, 0.04, 0.2))
		tw.tween_callback(func() -> void:
			if gen == _gen:
				_wreck(g + Vector3.UP * 0.2, 3.4 if tag == "aslam_big" else 2.6, 1.3 if tag == "aslam_big" else 1.0, Vector3.DOWN))
	var cam := _cam()
	if big:
		cam.slam(0.7 if tag == "aslam_big" else 0.5)
		cam.fov_punch(7.0)
		cam.impact(0.25)
		Sfx.play("quake", -4.0, 1.0)
	else:
		cam.add_trauma(0.25)
	Sfx.play("punch_heavy", 0.0, 0.7)
	if c.distance_to(tp) > 30.0:
		_grab = {}


## 砸地（本机 / 联机共用）。第二版：大坑的画面 + 放射裂纹 + 平躺 / 立着两圈空间波动 + 碎块 + 往上迸的金针
static func _slam_fx(at: Vector3, scale: float, col: Color, ground: bool) -> void:
	var aw := col.g < 0.6
	var p := FzFx.pal(aw)
	Vfx.shockwave(at + Vector3.UP * 0.3, Vector3.UP, p["hot"], 1.6 * scale)
	Vfx.space_ring(at + Vector3.UP * 0.6, 2.6 * scale, p["fx"], 0.4, 0.05)
	CgFx.needles(at + Vector3.UP * 0.3, Vector3.UP, 0, p["fx"], aw, 3.4 * scale, 0.4, 0.1, 18)
	Vfx.debris(at + Vector3.UP * 0.4, Vector3.UP, ROCK, 8 if Vfx.lite else 14, 9.0 * scale, 1.4)
	if ground:
		FzFx.crater_fx(at, 2.6 * scale, aw, scale >= 0.9)
		HeroFx.block_ring(at, 3.2 * scale, ROCK, 8 if Vfx.lite else 12, 0.7, 1.5 * scale, 0.35)


# ---------- Q 不动明王 / 金钟罩 ----------

func _stance_begin(kind: String) -> bool:
	var air := player.air
	var dur := BELL_T if kind == "bell" else Q_T
	if not air.start_parry(dur + 0.1, 0.0, 0):
		return false
	air.parry_max = 0      # 招架次数 0：真有漏过钩子的一下，也不会走苍鸿的闪身反斩
	air.rig.play("fz_aq" if kind == "bell" else "fz_q")
	_stance = kind
	_st_t = 0.0
	_st_dur = dur
	_st_ctr = -10.0
	_st_n = 0
	var c := player.center()
	var col := pal_col(kind == "bell")
	if kind == "bell":
		stat["bell"] = int(stat["bell"]) + 1
		_bell_hp = units(BELL_HP)
		_bell_c = c
		_bell = _bell_node(c, BELL_VIS, dur)
	else:
		stat["q"] = int(stat["q"]) + 1
		_stance_fx(c, col)
		# 第二版：身后轰地燃起一圈不动明王的火光背 + 脚下梵文阵
		if _valid(_mand):
			_mand.call("finish", false)
		var m: Node3D = FzMandorla.new()
		m.set("follow", player.hero)
		m.set("fwd", _flat(air._fwd()))
		m.set("aw", false)
		m.set("dur", dur)
		m.set("end_r", Q_END_R)
		m.set("local", true)
		Vfx.root.add_child(m)
		_mand = m
	_beads("shield")
	_beads_t = 0.0
	HeroFx.send(player, FX_STANCE, c, _flat(air._fwd()), 1.0 if kind == "bell" else 0.0)
	Sfx.play("block", -4.0, 0.55)
	return true


## 架势收掉。full = 到时间自己收（不动明王一圈小震波 / 金钟钟鸣震开）；否则是被抓 / 打碎 / 闪走 / 出手
func _stance_end(full: bool, why := "") -> void:
	var kind := _stance
	_stance = ""
	var air := player.air
	if air.parry_t > 0.0:
		air.parry_t = 0.0
	var c := player.center()
	if kind == "bell":
		var bc := _bell_c
		if _bell != null and is_instance_valid(_bell):
			var b := _bell
			var tw := b.create_tween()
			tw.tween_method(func(v: float) -> void:
				if is_instance_valid(b):
					_bell_alpha(b, v), 1.0, 0.0, 0.3 if full else 0.15)
			tw.tween_callback(b.queue_free)
		_bell = null
		if full and _fruit_on():
			var hits := _area(bc, BELL_R + 1.0, {"dmg": units(BELL_END_DMG), "kb": 26.0, "stun": 0.9, "heavy": true, "launch": "fwd"})
			stat["q_end_hits"] = int(stat["q_end_hits"]) + hits.size()
			_ring_fx(bc, BELL_R + 1.0, CHIJIN, true)
			HeroFx.send(player, FX_STANCE_END, bc, Vector3.UP, 1.0)
			Sfx.play("quake", -3.0, 0.6)
			_cam().add_trauma(0.35)
		elif why == "break":
			_bell_break_fx(bc)
			HeroFx.send(player, FX_BELL_BREAK, bc, Vector3.UP, 0.0)
	elif kind == "q":
		if full and _fruit_on():
			stat["q_end"] = int(stat["q_end"]) + 1
			var hits2 := _area(c, Q_END_R, {"dmg": units(Q_END_DMG), "kb": 12.0, "stun": 0.5, "pstun": 0.4, "heavy": false})
			stat["q_end_hits"] = int(stat["q_end_hits"]) + hits2.size()
			if _valid(_mand):
				_mand.call("finish", true)      # 第二版：火光背收成一道火环贴地往外扫
				_mand = null
			else:
				FzMandorla.ring_sweep(Vector3(c.x, floor_y(c), c.z), Q_END_R, false)
			HeroFx.send(player, FX_STANCE_END, c, Vector3.UP, 0.0)
			Sfx.play("slam", -6.0, 0.9)
		elif why == "grab":
			stat["q_break"] = int(stat["q_break"]) + 1
			Vfx.glint(c, Color(0.75, 0.75, 0.8), 1.0)
	if _valid(_mand):
		_mand.call("finish", false)
	_mand = null
	_beads("orbit")
	if full and air.state == air.A.GUARD:
		air._to_idle()


static func _stance_fx(c: Vector3, col: Color) -> void:
	QiFx.wave(c - Vector3.UP * 0.8, 3.0, col, 0.35, true, 0.04)
	Vfx.glint(c + Vector3.UP * 0.2, Color.WHITE.lerp(col, 0.4), 1.2)
	Vfx.space_ring(c, 1.6, col, 0.3, 0.025)


static func _ring_fx(c: Vector3, r: float, col: Color, big: bool) -> void:
	QiFx.wave(c - Vector3.UP * 0.5, r, col, 0.45, false, 0.05 if big else 0.035)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(col, 0.4), 1.6 if big else 1.0)
	Vfx.space_ring(c, r * 0.6, col, 0.4, 0.04 if big else 0.025)


## 受击钩子（air_melee.receive_attack 在别的判断之前问）：{} 照常 / {"res": n} 已经结算完 / {"info": 换掉的参数}
func hurt_hook(src: Node3D, info: Dictionary) -> Dictionary:
	if not _fruit_on():
		return {}
	var air := player.air
	var grab := is_grab(info)
	var ranged := bool(info.get("ranged", false))
	var heavy := bool(info.get("heavy", false))
	var dmg := float(info.get("dmg", 8.0))
	var dir: Vector3 = info.get("dir", -air._fwd())
	if _stance != "" and air.state == air.A.GUARD:
		# 投技 / 带破防的近身重手：直接破架（照常结算 —— 这会儿还在护体里，破防的那一下就是护体被破）
		if grab or (bool(info.get("brk", false)) and not ranged):
			if _stance == "bell":
				_stance_end(false, "break")
				stat["bell_break"] = int(stat["bell_break"]) + 1
			else:
				_stance_end(false, "grab")
			last_hurt = {"kind": "break", "take": dmg}
			return {}
		if _stance == "bell" and ranged and is_instance_valid(src) and Proj.aim_of(src).distance_to(_bell_c) > BELL_R:
			# 金钟罩：钟外飞进来的弹回去
			stat["bell_reflect"] = int(stat["bell_reflect"]) + 1
			var back := _flat(Proj.aim_of(src) - _bell_c, -dir)
			if Proj.alive(src) and src != player:
				_hit_one(src, {"dmg": units(BELL_REFLECT), "dir": back, "kb": 8.0, "stun": 0.4, "heavy": false, "ranged": true})
			Vfx.blade_clash(_bell_c + back * BELL_R * 0.9, back, 0.9)
			Sfx.play("clash", -3.0, 0.7)
			last_hurt = {"kind": "reflect", "take": 0.0}
			return {"res": 1}
		var k := BELL_TAKE if _stance == "bell" else Q_TAKE
		if _fx_on:
			k *= FX_TAKE
		var take := dmg * k
		if _stance == "bell":
			_bell_hp -= dmg
			if _bell != null and is_instance_valid(_bell):
				_bell_alpha(_bell, 1.0, 1.0)
			if _bell_hp <= 0.0:
				stat["bell_break"] = int(stat["bell_break"]) + 1
				_stance_end(false, "break")
		if player.melee.hp - take <= 1.0:
			# 这一下扛不住：照常挨（_hurt 判陨落），架势散
			if _stance != "":
				_stance_end(false, "lethal")
			air._to_idle()
			var one0 := info.duplicate()
			one0["dmg"] = take
			last_hurt = {"kind": "lethal", "take": take}
			return {"info": one0}
		var arm := info.duplicate()
		arm["dmg"] = take * 2.0      # _armor_hit 扣一半
		air._armor_hit(arm, dir, heavy)
		stat["q_take"] = float(stat["q_take"]) + take
		stat["q_hits"] = int(stat["q_hits"]) + 1
		var ctr := false
		if _stance == "q" and not ranged and _st_n < Q_CTR_MAX and _clock - _st_ctr >= Q_CTR_GAP:
			ctr = _q_counter(src)
		last_hurt = {"kind": _stance if _stance != "" else "stance_gone", "take": take, "ctr": ctr}
		return {"res": 0}
	# 平时：法相减伤 + 金刚身（击退 / 击飞 ×0.7，投技不减）
	var one := info.duplicate()
	var changed := false
	if _fx_on:
		one["dmg"] = dmg * FX_TAKE
		stat["fx_take"] = int(stat["fx_take"]) + 1
		changed = true
	if not grab:
		one["kb"] = float(info.get("kb", 22.0 if heavy else 6.0)) * KB_TAKE
		stat["kb_cut"] = int(stat["kb_cut"]) + 1
		changed = true
	last_hurt = {"kind": "plain", "take": float(one.get("dmg", dmg)), "kb": float(one.get("kb", 0.0))}
	return {"info": one} if changed else {}


## 不动明王反震：来犯者（法相中 = 身周一圈）挨 0.6、被震开、硬直 0.8
func _q_counter(src: Node3D) -> bool:
	_st_ctr = _clock
	_st_n += 1
	var c := player.center()
	var info := {"dmg": units(Q_CTR), "kb": 16.0, "stun": Q_CTR_STUN, "pstun": Q_CTR_STUN, "heavy": false}
	var n := 0
	if _fx_on:
		n = _area(c, Q_FX_R, info).size()
	elif is_instance_valid(src) and src != player and Proj.alive(src):
		var d := _flat(Proj.aim_of(src) - c, player.air._fwd())
		info["dir"] = d
		info["contact"] = Proj.aim_of(src) - d * minf(Proj.body_r(src), 0.6)
		if _hit_one(src, info) >= 0:
			n = 1
	if n <= 0:
		return false
	stat["q_ctr"] = int(stat["q_ctr"]) + 1
	var col := _col()
	var dir := _flat(Proj.aim_of(src) - c, player.air._fwd()) if is_instance_valid(src) else player.air._fwd()
	if _fx_on:
		_counter_fx(c, dir, col, Q_FX_R)
	if _valid(_mand):
		_mand.call("flare", dir)      # 第二版：火光背一涨 + 往来犯者推一记短掌 + 立着的空间波动
	else:
		FzMandorla.counter_fx(c, dir, false)
	var b := _fzb()
	if b != null:
		b.call("fist_flare", 1.0)
	HeroFx.send(player, FX_COUNTER, c, dir, Q_FX_R if _fx_on else 0.0)
	Combat.hitstop(0.07)
	_cam().add_trauma(0.3)
	Sfx.play("clash", -2.0, 0.7)
	Sfx.play("punch_heavy", -2.0, 0.6)
	return true


static func _counter_fx(c: Vector3, dir: Vector3, col: Color, r: float) -> void:
	if r > 0.0:
		_ring_fx(c, r, col, false)
	else:
		Vfx.shockwave(c + dir * 0.8, dir, Color.WHITE.lerp(col, 0.4), 1.3)
		Vfx.space_ring(c + dir * 0.9, 1.3, col, 0.3, 0.04)
	Vfx.glint(c, Color.WHITE.lerp(col, 0.4), 1.3)


## 金钟：青铜大钟（法相同款半透材质）从头顶罩下来
static func _bell_node(c: Vector3, r: float, dur: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var root := Node3D.new()
	Vfx.root.add_child(root)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.55
	cm.bottom_radius = r
	cm.height = r * 1.3
	cm.radial_segments = 20
	cm.rings = 1
	cm.cap_bottom = false
	mi.mesh = cm
	var md := ShaderMaterial.new()
	md.shader = SH_DEPTH
	var mb := ShaderMaterial.new()
	mb.shader = SH_BODY
	mb.render_priority = 1
	mb.set_shader_parameter("bronze", CHIJIN)
	mb.set_shader_parameter("inner", Color(0.55, 0.28, 0.14))
	mb.set_shader_parameter("body_a", 0.12)
	mb.set_shader_parameter("near_fade", Vector2(1.0, 2.5))
	md.set_shader_parameter("near_fade", Vector2(1.0, 2.5))
	md.next_pass = mb
	mi.material_override = md
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var g := Vector3(c.x, c.y - 1.0, c.z)
	root.global_position = g + Vector3.UP * (r * 0.65 + 6.0)
	root.set_meta("mats", [md, mb])
	var tw := root.create_tween()
	tw.tween_property(root, "global_position", g + Vector3.UP * r * 0.65, 0.16).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(root):
			_ring_fx(g + Vector3.UP * 0.6, BELL_R, CHIJIN, false)
			Sfx.play("slam", -4.0, 0.6))
	if dur > 0.0:
		var t2 := root.create_tween()
		t2.tween_interval(dur + 0.4)
		t2.tween_callback(root.queue_free)      # 兜底（本机的由架势收掉时释放；联机的到点自己走）
	return root


static func _bell_alpha(b: Node3D, v: float, fl := 0.0) -> void:
	var ms: Variant = b.get_meta("mats", [])
	if ms is Array and (ms as Array).size() == 2:
		((ms as Array)[0] as ShaderMaterial).set_shader_parameter("alpha", v)
		((ms as Array)[1] as ShaderMaterial).set_shader_parameter("alpha", v)
		((ms as Array)[1] as ShaderMaterial).set_shader_parameter("flash", fl)


static func _bell_break_fx(c: Vector3) -> void:
	Vfx.debris(c, Vector3.UP, [CHIJIN, BRONZE, Color(0.5, 0.32, 0.16)], 10 if Vfx.lite else 18, 9.0, 1.4)
	Vfx.shockwave(c, Vector3.UP, CHIJIN, 1.6)
	Sfx.play("ice_shatter", -2.0, 0.6)


# ---------- R 法天象地 ----------

func _fx_begin() -> void:
	if _fx_on:
		return
	_fx_on = true
	_fx_t = FX_T
	_fx_age = 0.0
	_wave_t = 0.4
	stat["fx"] = int(stat["fx"]) + 1
	if _fx != null and is_instance_valid(_fx):
		_fx.queue_free()
	_fx = FzFaxiang.make(player.hero, _look_aw(), true)      # 第二版：红火金刚模型的金刚法相（10.5 米，从身后的曼荼罗里升起）
	player.air._layer_moves = _fx_moves()
	_beads("hide")      # 念珠飞上去、化作法相脖子上的项链
	var c := player.center()
	_fx_on_fx(c, _col())
	HeroFx.send(player, FX_FX_ON, c, Vector3.UP, 1000.0 if _look_aw() else 0.0)
	var cam := _cam()
	cam.fov_punch(-5.0)
	cam.add_trauma(0.3)
	Sfx.play("awaken", -4.0, 0.7)
	Sfx.play("quake", -8.0, 0.8)


static func _fx_on_fx(c: Vector3, col: Color) -> void:
	QiFx.wave(c - Vector3.UP * 0.8, 8.0, col, 0.6, false, 0.05)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(col, 0.3), 1.8)
	Vfx.line_sparks(c - Vector3.UP * 0.5, Vector3.UP, Color.WHITE.lerp(col, 0.5), 10 if Vfx.lite else 20, 18.0, 30.0, 0.6)


## 法相收掉（不判伤害）：M1 还回英雄的、冷却从这会儿起算
func _fx_end_now(fade: float) -> void:
	if not _fx_on and _fx == null:
		return
	var was := _fx_on
	_fx_on = false
	if _fx != null and is_instance_valid(_fx):
		_fx.call("dismiss", maxf(fade, 0.7))
	_fx = null
	_beads_t = 0.4
	if was:
		stat["fx_end"] = int(stat["fx_end"]) + 1
		if _fruit_on():
			player.air._layer_moves = def.get("moves", {})
			cds[3] = _cd_full(3, false)


## 再按 R：法相一掌镇地（身前 6 米圈）再收
func _fx_slam() -> void:
	var c := player.center()
	var fwd: Vector3 = player.air._fwd()
	var at := c + _flat(fwd) * 3.5
	var hits := _area(at, FX_END_R, {"dmg": units(FX_END_DMG), "kb": 20.0, "stun": 0.9, "heavy": true, "launch": "down"})
	stat["fx_slam_hits"] = int(stat["fx_slam_hits"]) + hits.size()
	var f := _flat(fwd)
	var from := at + Vector3.UP * 12.0 - f * 4.0
	if _valid(_fx):
		from = _fx.call("hand_pos")
	FzFaxiang.sky_palm(at, from, FX_END_R, _look_aw(), 0.18, true)      # 第二版：法相一掌镇地（大掌 + 大坑 + 空间裂缝）
	HeroFx.send(player, FX_FX_END, at, f, FX_END_R + (1000.0 if _look_aw() else 0.0))
	var gy := floor_y(at)
	if at.y - gy < 7.0:
		var g := Vector3(at.x, gy + 0.3, at.z)
		_wreck(g, 3.4, 1.2, Vector3.DOWN)
		_finger_trench(g, f, FX_END_R * 1.7, 0.9)
	var cam := _cam()
	cam.slam(0.55)
	cam.fov_punch(5.0)
	cam.impact(0.25)
	Sfx.play("quake", -2.0, 0.8)
	Sfx.play("fist_boom", -2.0, 0.55)
	# 机制照旧当场收（M1 还回、冷却起算）；画面上法相等这一掌落地（0.18 秒）再碎成金光
	var fxn := _fx
	_fx = null
	_fx_end_now(0.45)
	if _valid(fxn):
		FzFx.later(0.24, func() -> void:
			if is_instance_valid(fxn):
				fxn.call("dismiss", 0.8))


## 法相中的 M1：英雄五段原样（姿势 / 节奏 / 连段派生都不变）、判定 +1.2 米、每下 +0.15、画面换成法相掌击；第四掌挂佛印
func _fx_moves() -> Dictionary:
	var air := player.air
	var out: Dictionary = (def.get("moves", {}) as Dictionary).duplicate()
	for arr: Variant in [air.get("_chain_base"), air.get("_chain_awake")]:
		if not (arr is Array):
			continue
		var a := arr as Array
		for j in a.size():
			var id := str(a[j])
			if out.has(id):
				continue
			var m: Dictionary = (air._mv(id) as Dictionary).duplicate()
			m["dmg"] = float(m.get("dmg", 0.0)) + FX_M1_DMG
			m["reach"] = float(m.get("reach", 0.0)) + FX_M1_REACH
			if m.has("aoe"):
				m["aoe"] = float(m["aoe"]) * 1.6
			m.erase("proj")
			m.erase("qi")
			m["fx"] = "fz_m1"
			m["fz_n"] = j
			out[id] = m
	return out


func _m1_hit(id: String, data: Dictionary) -> void:
	stat["fx_m1"] = int(stat["fx_m1"]) + 1
	var air := player.air
	var hit := bool(data.get("hit", false))
	var pos: Vector3 = data.get("pos", player.center() + air._fwd() * 1.6)
	var aw := _look_aw()
	var col := _col()
	var dir := _flat(pos - player.center(), air._fwd())
	var from := pos - dir * 4.0 + Vector3.UP * 8.0
	if _fx != null and is_instance_valid(_fx):
		from = _fx.call("hand_pos")
	FzFaxiang.m1_palm(pos, from, aw, hit and int(air._mv(id).get("fz_n", 0)) >= 3)      # 第二版：法相的巨掌从天上拍下来
	if hit:
		_cam().add_trauma(0.1)
		var gy := floor_y(pos)
		if pos.y - gy < 4.0 and int(air._mv(id).get("fz_n", 0)) >= 3:
			_wreck(Vector3(pos.x, gy + 0.3, pos.z), 1.8, 0.6, Vector3.DOWN)      # 第四掌往下按：地上一个小坑
	if not hit:
		return
	HeroFx.send(player, FX_M1, pos, dir, 1000.0 if aw else 0.0)
	var t: Variant = data.get("target", null)
	if not is_instance_valid(t) or not Proj.alive(t as Node3D):
		return
	var j := int(air._mv(id).get("fz_n", 0))
	if j == 3:
		_mark(t)
	elif _consume_mark(t):
		# 印爆：+0.4、短硬直
		stat["burst"] = int(stat["burst"]) + 1
		_hit_one(t as Node3D, {"dmg": units(FX_BURST), "dir": dir, "kb": 4.0, "stun": FX_BURST_STUN, "pstun": FX_BURST_STUN, "heavy": false})
		Vfx.shockwave(pos, Vector3.UP, Color.WHITE.lerp(col, 0.3), 1.5)
		Vfx.space_ring(pos, 2.0, col, 0.35, 0.05)
		Sfx.play("punch_heavy", 0.0, 0.6)
		_cam().impact(0.2)


## 法相掌击的画面：一只半透的方块巨掌从法相的手（from；联机没有就从接触点后上方）飞到接触点，按下去一枚掌印 + 冲击 + 碎屑；
## 离地近就在地上荡一圈涟漪、崩几块碎石
static func _m1_fx(pos: Vector3, dir: Vector3, col: Color, hit: bool, from := Vector3.INF) -> void:
	if not HeroFx.ok():
		return
	var dd := _flat(dir)
	var st := from if from != Vector3.INF else pos - dd * 4.0 + Vector3.UP * 3.0
	var fly := (pos - st)
	var fd := fly.normalized() if fly.length_squared() > 0.01 else dd
	var blk := _rp_node(2.2, col, _rp_push_basis(fd), st, 0.5)
	var tw := blk.create_tween()
	tw.tween_property(blk, "global_position", pos - fd * 0.6, 0.07).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(blk):
			blk.queue_free())
	var t2 := Vfx.root.create_tween()
	t2.tween_interval(0.07)
	t2.tween_callback(func() -> void:
		if not HeroFx.ok():
			return
		_palm_splash(pos, fd, 1.6 if hit else 1.1, col, hit)
		if hit:
			var gy := _floor_at(pos)
			if gy > -1e8 and pos.y - gy < 6.0:
				var g := Vector3(pos.x, gy, pos.z)
				QiFx.wave(g + Vector3.UP * 0.2, 3.5, col, 0.35, false, 0.03)
				Vfx.debris(g + Vector3.UP * 0.2, Vector3.UP, ROCK, 5 if Vfx.lite else 8, 5.0, 0.9))


## 天降掌（法相中的 E）：掌印从目标头顶十几米拍下来（4 米圈）；打中的挂佛印
func _sky_palm(t: Node3D) -> void:
	stat["sky"] = int(stat["sky"]) + 1
	var c := player.center()
	var at := c + _flat(player.air._fwd()) * 12.0
	if t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(c) < 36.0:
		at = Proj.aim_of(t)
	var f := _flat(at - c, player.air._fwd())
	var from := at + Vector3.UP * 12.0 - f * 4.0
	if _valid(_fx):
		from = _fx.call("hand_pos")
	FzFaxiang.sky_palm(at, from, FX_SKY_R, _look_aw(), 0.26)      # 第二版：法相抡臂，一只 7 米的巨掌从它手上斜着拍到目标
	HeroFx.send(player, FX_SKY, at, f, FX_SKY_R + (1000.0 if _look_aw() else 0.0))
	var gen := _gen
	var tw := player.create_tween()
	tw.tween_interval(0.26)
	tw.tween_callback(func() -> void:
		if gen != _gen:
			return
		var hits := _area(at, FX_SKY_R, {"dmg": units(FX_SKY_DMG), "kb": 18.0, "stun": 0.9, "heavy": true, "launch": "down", "dir": Vector3.DOWN})
		stat["sky_hits"] = int(stat["sky_hits"]) + hits.size()
		for e: Variant in hits:
			_mark(e)
		var gy := floor_y(at)
		if at.y - gy < 6.0:
			var g := Vector3(at.x, gy + 0.3, at.z)
			_wreck(g, 2.6, 1.0, Vector3.DOWN)
			_finger_trench(g, f, FX_SKY_R * 1.7, 0.7)
		_cam().add_trauma(0.2)
		Sfx.play("slam", -2.0, 0.7))


## 地上按出五道指沟（kit.trench，同化龙摆尾犁沟的做法）：掌心在 g、指尖朝 f、掌宽 width（和 _rp_down_basis 的方块巨掌对齐）
func _finger_trench(g: Vector3, f: Vector3, width: float, power: float) -> void:
	var ff := _flat(f)
	var xr := -ff.cross(Vector3.UP).normalized()      # 方块巨掌的局部 x
	var k := width / RP_W
	for fg: Array in [[-2.95, 5.4], [-0.98, 6.2], [0.98, 5.7], [2.9, 4.5]]:
		var a := g + xr * float(fg[0]) * k + ff * 0.4 * k
		var b := a + ff * float(fg[1]) * k
		trench(a, b, maxf(0.5, 1.6 * k), power)
	var ta := g + xr * -3.6 * k + ff * -3.4 * k
	trench(ta, ta + (xr * -0.62 + ff * 0.78).normalized() * 5.2 * k, maxf(0.5, 1.8 * k), power)
	stat["trench"] = int(stat.get("trench", 0)) + 5


## 一只大掌从 pos 头顶落下（fall 秒），按下去一圈波
static func _sky_fx(pos: Vector3, r: float, col: Color, fall: float, f := Vector3.FORWARD) -> void:
	if not HeroFx.ok():
		return
	var top := pos + Vector3.UP * 13.0
	var width := minf(r * 1.7, 7.0)      # 镇地的 6 米圈画 7 米宽的掌就够了（再大镜头就埋在掌底下）
	# 掌心朝下的方块巨掌 + 掌底一枚掌印（从侧面看是巨掌，从上往下看是掌印）
	var root := Node3D.new()
	Vfx.root.add_child(root)
	root.global_position = top
	var blk := _rp_node(width, col, _rp_down_basis(f), top, 0.45)
	blk.reparent(root)
	var pr := _print_node(width * 1.05, col, _ground_basis(f), top - Vector3.UP * 0.1, 0.8)
	pr.reparent(root)
	var tw := root.create_tween()
	tw.tween_property(root, "global_position", pos + Vector3.UP * 0.5, fall).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(pr):
			(pr.material_override as ShaderMaterial).set_shader_parameter("alpha", v * 0.8)
		if is_instance_valid(blk):
			(blk.material_override as StandardMaterial3D).albedo_color.a = v * 0.45
			((blk.material_override as StandardMaterial3D).next_pass as StandardMaterial3D).albedo_color.a = v * 0.65, 1.0, 0.0, 0.14)
	tw.tween_callback(root.queue_free)
	var t2 := Vfx.root.create_tween()
	t2.tween_interval(fall)
	t2.tween_callback(func() -> void:
		if not HeroFx.ok():
			return
		_ring_fx(pos, r, col, true)
		Vfx.line_sparks(pos, Vector3.UP, Color(1.0, 0.9, 0.62).lerp(col, 0.4), 8 if Vfx.lite else 14, 12.0, 70.0, 0.4)
		var gy := _floor_at(pos)
		if gy > -1e8 and pos.y - gy < 6.0:
			var g := Vector3(pos.x, gy, pos.z)
			_ground_print(g, f, width, col, 1.1)
			Vfx.debris(g + Vector3.UP * 0.3, Vector3.UP, ROCK, 8 if Vfx.lite else 14, 8.0, 1.2)
			HeroFx.block_ring(g, r * 0.8, ROCK, 6 if Vfx.lite else 10, 0.55, 1.1, 0.3)
		else:
			_palm_splash(pos, Vector3.DOWN, width * 0.6, col, true))


# ---------- 觉醒 E 千手佛光 ----------

func _qianshou(t: Node3D) -> void:
	stat["ae"] = int(stat["ae"]) + 1
	var d0 := aim_dir(t)
	var gen := _gen
	for i in AE_N:
		var last := i == AE_N - 1
		var ang := float(AE_ANG[i])
		var tw := player.create_tween()
		tw.tween_interval(AE_GAP * float(i))
		tw.tween_callback(func() -> void:
			if gen != _gen or not _fruit_on():
				return
			var d := d0.rotated(Vector3.UP, ang)
			var o := player.center() + _flat(d) * 0.9 + Vector3.UP * (0.4 if i % 2 == 0 else -0.2)
			var info := {"dmg": units(AE_DMG), "kb": 26.0 if last else 4.0, "stun": 0.9 if last else 0.45, "pstun": 0.45, "heavy": last,
				"ranged": true, "launch": "fwd" if last else "", "dir": d}
			# 第二版：每一掌从身后千手的扇面上那一只手推出去（赤金小巨掌，最后一掌大一号）
			var f0 := _flat(d0)
			var rt := f0.cross(Vector3.UP).normalized()
			var fa := lerpf(-1.2, 1.2, float(i) / float(AE_N - 1)) * (1.0 if i % 2 == 0 else -1.0)
			var from := player.center() - f0 * 0.6 + (Vector3.UP * cos(fa) + rt * sin(fa)) * 2.2 + Vector3.UP * 0.6
			_palm_launch(o, d, 1.3 if not last else 1.8, PALM_RANGE, info, true, null, true, from)
			_cam().add_trauma(0.12)
			Sfx.play("punch_heavy", -5.0, 1.0 + 0.05 * float(i)))


## 身后千手（第二版）：一面赤金的火光背 + 一圈扇形张开的金刚手（方块件，掌心朝前），一只只弹出来、1.1 秒后淡掉
static func _hands_fx(c: Vector3, fwd: Vector3, _col_unused: Color) -> void:
	if not HeroFx.ok():
		return
	var f := _flat(fwd)
	var right := f.cross(Vector3.UP).normalized()
	var n := 8 if Vfx.lite else 12
	var hub := c - f * 0.6 + Vector3.UP * 0.6      # 身后肩头那一圈：别贴到镜头上
	var fm := FzFx.fx_mat(2, true, 0.0)
	fm.set_shader_parameter("ring_r", 0.7)
	fm.render_priority = 1
	var fl := MeshInstance3D.new()
	fl.mesh = FzFx.quad()
	fl.material_override = fm
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(fl)
	fl.global_transform = Transform3D(Basis(Vector3.UP.cross(f).normalized() * 5.2, Vector3.UP * 5.2, f), hub - f * 0.3)
	var tf := fl.create_tween()
	tf.tween_method(func(v: float) -> void: fm.set_shader_parameter("alpha", v), 0.0, 0.9, 0.15)
	tf.tween_interval(0.85)
	tf.tween_method(func(v: float) -> void: fm.set_shader_parameter("alpha", v), 0.9, 0.0, 0.3)
	tf.tween_callback(fl.queue_free)
	for i in n:
		var a := lerpf(-1.35, 1.35, float(i) / float(n - 1))
		var out := (Vector3.UP * cos(a) + right * sin(a)).normalized()
		var o := hub + out * 2.3
		var hn := FzFx.palm_node(1.3, true)
		var bs := Basis((-f).cross(out).normalized(), -f, out)      # 掌心朝前（本地 -Y → 前）、指尖朝外
		FzFx.palm_place(hn, o, bs, 0.2)
		FzFx.palm_fade(hn, 1.0, 0.4)
		var tw := hn.create_tween()
		tw.tween_interval(0.025 * float(i))
		tw.tween_method(func(v: float) -> void:
			if is_instance_valid(hn):
				FzFx.palm_place(hn, o, bs, lerpf(0.2, 1.3, v)), 0.0, 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.85)
		tw.tween_method(func(v: float) -> void: FzFx.palm_fade(hn, v), 1.0, 0.0, 0.25)
		tw.tween_callback(hn.queue_free)


# ---------- 觉醒 R 如来神掌（终结）----------

## 先锁定面前 40 米内最近的敌人位置（之后不跟：地上掌影预警 1 秒，能跑出去），交给 rulai_palm.gd 演；没有那个文件就简易版
func _rulai_begin(t: Node3D) -> void:
	stat["rulai"] = int(stat["rulai"]) + 1
	var c := player.center()
	var fwd := _flat(player.air._fwd())
	var best: Node3D = t if t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(c) <= RULAI_SEEK else null
	if best == null:
		var bd := INF
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var d := Proj.aim_of(e) - c
			if d.length() > RULAI_SEEK or _flat(d).dot(fwd) < -0.2:
				continue
			if d.length() < bd:
				bd = d.length()
				best = e
	var at := Proj.aim_of(best) if best != null else c + fwd * 14.0
	var gy := floor_y(at)
	var pos := Vector3(at.x, gy, at.z) if at.y - gy < 10.0 else at
	_rulai_pos = pos
	_rulai_done = false
	player.set_invuln(3.4)
	if ResourceLoader.exists(RULAI_PATH):
		var s: Variant = load(RULAI_PATH)
		if s is GDScript and (s as GDScript).has_method("play"):
			var n: Variant = (s as GDScript).call("play", self, pos, CHIJIN)
			if n is Node and is_instance_valid(n):
				_rulai = n as Node
				stat["rulai_path"] = "rulai_palm"
				# rulai_palm.gd 落掌时自己走 kit.hit_area 判伤害（工作者 B 的接口说明）：这边不再补判；它要是发 landed(pos) 就交给 rulai_land
				_rulai_done = true
				if _rulai.has_signal("landed"):
					_rulai_done = false
					_rulai.connect("landed", rulai_land)
				HeroFx.send(player, FX_RULAI, pos, fwd, 0.0)
				if _rulai.has_signal("finished"):
					_rulai.connect("finished", _rulai_finish, CONNECT_ONE_SHOT)
				else:
					_rulai_fallback_timer(3.0)
				return
	stat["rulai_path"] = "fallback"
	_rulai_fallback(pos)


## 落掌判伤害（rulai_palm.gd 落掌那一刻可以直接调；它不调就在 finished 时补一次）。只判一次
func rulai_land(pos: Vector3 = Vector3.INF) -> int:
	if _rulai_done or not _fruit_on():
		return 0
	_rulai_done = true
	var at := _rulai_pos if pos == Vector3.INF else pos
	var hits := _area(at + Vector3.UP * 0.8, RULAI_R, {"dmg": units(RULAI_DMG), "kb": 34.0, "stun": 1.2, "heavy": true, "brk": true, "launch": "down",
		"dir": Vector3.DOWN})
	stat["rulai_hits"] = int(stat["rulai_hits"]) + hits.size()
	var gy := floor_y(at)
	if at.y - gy < 8.0:
		_wreck(Vector3(at.x, gy + 0.3, at.z), RULAI_R * 0.7, 2.0, Vector3.DOWN)
	return hits.size()


func _rulai_finish() -> void:
	if not _rulai_done:
		rulai_land()
	_rulai = null
	if _fruit_on():
		finish_all()


func _rulai_fallback_timer(sec: float) -> void:
	var gen := _gen
	var tw := player.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(func() -> void:
		if gen == _gen:
			_rulai_finish())


## 简易版：地上一圈赤金掌影预警 1 秒 → 一只大掌拍下（9 米圈 3.0、破防）→ 收
func _rulai_fallback(pos: Vector3) -> void:
	var gen := _gen
	_warn_fx(pos, RULAI_R, RULAI_WARN)
	var tw := player.create_tween()
	tw.tween_interval(RULAI_WARN - 0.3)
	tw.tween_callback(func() -> void:
		if gen == _gen:
			_sky_fx(pos, RULAI_R, CHIJIN, 0.3)
			HeroFx.send(player, FX_RULAI, pos, Vector3.UP, RULAI_R))
	tw.tween_interval(0.3)
	tw.tween_callback(func() -> void:
		if gen != _gen:
			return
		rulai_land(pos)
		var cam := _cam()
		cam.slam(0.9)
		cam.fov_punch(10.0)
		cam.impact(0.4)
		Sfx.play("quake", 0.0, 0.6))
	tw.tween_interval(0.6)
	tw.tween_callback(func() -> void:
		if gen == _gen:
			_rulai_finish())


## 地上的预警：一圈慢慢收紧的赤金波纹
static func _warn_fx(pos: Vector3, r: float, dur: float) -> void:
	var n := 3
	for i in n:
		var tw := Vfx.root.create_tween()
		tw.tween_interval(dur * float(i) / float(n))
		tw.tween_callback(QiFx.wave.bind(pos + Vector3.UP * 0.3, r, CHIJIN, dur / float(n) + 0.2, true, 0.04))


# ---------- 联机画面（别人那边只画不判伤害）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col_unused: Color) -> void:
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	var col := _pal_col(aw)
	var tree: SceneTree = Vfx.root.get_tree() if HeroFx.ok() else null
	match kind:
		FX_EAT:
			_burst_fx(pos, aw)
			_bloom_fx(pos, aw)
		FX_END:
			_end_fx(pos, aw)
		FX_PALM:
			# 第二版：一样的大手印节点（不犁沟、不炸坑），FX_PALM_HIT 来了找它炸
			if HeroFx.ok():
				var w := clampf(v, 0.5, 4.0)
				var n: Node3D = FzPalm.new()
				n.set("aw", aw)
				n.set("local", false)
				n.set("w", w)
				n.set("small", aw)
				n.set("height", (3.2 if w < 1.6 else 4.2) if aw else lerpf(FzPalm.H0, FzPalm.H1, clampf((w - PALM_W) / (PALM_W_FULL - PALM_W), 0.0, 1.0)))
				n.set("k", 1.0 if w > PALM_W_FULL - 0.05 and not aw else 0.0)
				n.set("length", PALM_RANGE)
				n.set("speed", PALM_SPD)
				n.position = pos
				Vfx.root.add_child(n)
				n.call("launch", pos, dir)
		FX_ARM:
			if HeroFx.ok():
				var a: Node3D = FzArm.new()
				a.set("root_pos", pos)
				a.set("aim", pos + dir.normalized() * clampf(v, 2.0, 30.0))
				a.set("aw", aw)
				a.set("local", false)
				a.set("reach_t", 0.22)
				a.set("hand_h", 4.6 if aw else 4.0)
				Vfx.root.add_child(a)
		FX_CATCH:
			_catch_fx(pos, dir, col)
			if tree != null:
				var ra := FzArm.remote_near(tree, pos, 0)
				if ra != null:
					ra.call("catch_at", pos)
		FX_SLAM:
			var gy := _floor_at(pos)
			_slam_fx(pos, clampf(v, 0.3, 2.0), col, gy > -1e8 and pos.y - gy < 1.0)
			if tree != null and v > 0.8:
				var rs := FzArm.remote_near(tree, pos + Vector3.UP * 1.1, 1)
				if rs != null:
					rs.call("slam", pos)
		FX_STANCE:
			if v > 0.5:
				_bell_node(pos, BELL_VIS, BELL_T)
			else:
				_stance_fx(pos, BRONZE)
				if HeroFx.ok():
					var m: Node3D = FzMandorla.new()
					m.position = pos
					m.set("fwd", _flat(dir))
					m.set("dur", Q_T)
					m.set("end_r", Q_END_R)
					m.set("local", false)
					Vfx.root.add_child(m)
		FX_STANCE_END:
			if v > 0.5:
				_ring_fx(pos, BELL_R + 1.0, CHIJIN, true)
			else:
				if tree != null:
					var rm := FzMandorla.remote_near(tree, pos)
					if rm != null:
						rm.call("finish", false)
				FzMandorla.ring_sweep(Vector3(pos.x, FzFx.floor_at(pos), pos.z), Q_END_R, false)
		FX_COUNTER:
			if v > 0.0:
				_counter_fx(pos, dir, BRONZE, v)
			var rc: Node3D = FzMandorla.remote_near(tree, pos) if tree != null else null
			if rc != null:
				rc.call("flare", dir)
			else:
				FzMandorla.counter_fx(pos, dir, false)
		FX_FX_ON:
			_fx_on_fx(pos, col)
		FX_FX_END:
			var fe: Node3D = FzFaxiang.near_of(tree, pos) if tree != null else null
			var fr := pos + Vector3.UP * 12.0 - _flat(dir) * 4.0
			if fe != null:
				fr = fe.call("hand_pos")
				fe.call("strike", 0.4)
			FzFaxiang.sky_palm(pos, fr, clampf(v, 1.0, 12.0), aw, 0.18, true)
		FX_SKY:
			var fs: Node3D = FzFaxiang.near_of(tree, pos) if tree != null else null
			var fr2 := pos + Vector3.UP * 12.0 - _flat(dir) * 4.0
			if fs != null:
				fr2 = fs.call("hand_pos")
				fs.call("strike", 0.5)
			FzFaxiang.sky_palm(pos, fr2, clampf(v, 1.0, 12.0), aw, 0.26)
		FX_M1:
			var fm: Node3D = FzFaxiang.near_of(tree, pos) if tree != null else null
			var fr3 := pos - _flat(dir) * 4.0 + Vector3.UP * 8.0
			if fm != null:
				fr3 = fm.call("hand_pos")
				fm.call("strike", 0.34)
			FzFaxiang.m1_palm(pos, fr3, aw)
		FX_PALM_HIT:
			if tree == null or not FzPalm.remote_pin(tree, pos, dir):
				FzPalm.burst_fx(pos, dir, 3.0, aw, v > 2.0)
		FX_HANDS:
			_hands_fx(pos, dir, col)
		FX_BELL_BREAK:
			_bell_break_fx(pos)
		FX_RULAI:
			# 本机走的是 rulai_palm.gd（roll 0）→ 对面放它的 remote_play；本机是简易版（roll = 半径）→ 对面画一只大掌拍下
			if v < 0.5 and ResourceLoader.exists(RULAI_PATH):
				var s: Variant = load(RULAI_PATH)
				if s is GDScript and (s as GDScript).has_method("remote_play"):
					(s as GDScript).call("remote_play", pos, dir, CHIJIN)
					return
			_sky_fx(pos, clampf(v, 1.0, 12.0) if v >= 0.5 else RULAI_R, CHIJIN, 0.3)


# ---------- 预热（hero_fx.warm 对 KITS 里的脚本自动调）----------

## 按真实的调用路径各放一次：题字、方块掌（不透明 + 加色两种）、佛印（公告板材质）、法相（带骨骼的网格 × 两遍材质）、
## 金钟 / 天降掌（静态网格 × 同一对材质：带骨骼和不带骨骼是两份着色器）、各种波纹
static func warm(holder: Node3D, at: Vector3, right: Vector3) -> void:
	if not HeroFx.ok() or holder == null or not holder.is_inside_tree():
		return
	var up := Vector3.UP
	var fwd := up.cross(right).normalized()
	var p := at + up * 0.3
	InheritCine.warm(holder, [str(FzDef.DEF.get("name", "金刚佛掌"))])
	_palm_fly(p - right, fwd, 1.0, 1.0, BRONZE)
	_palm_splash(p + up, fwd, 1.0, CHIJIN, true)
	_ground_print(p - up, fwd, 1.0, BRONZE, 0.3)
	_m1_fx(p + right, fwd, CHIJIN, true)
	_sky_fx(p + fwd * 2.0, 1.0, BRONZE, 0.1)
	var mk := _mark_node(BRONZE)
	if mk != null:
		mk.global_position = p + up * 0.8
		var tw := mk.create_tween()
		tw.tween_interval(0.6)
		tw.tween_callback(mk.queue_free)
	var bell := _bell_node(p + fwd * 3.0, 1.0, 0.5)
	if bell != null:
		_bell_alpha(bell, 0.8)
	_stance_fx(p, BRONZE)
	_slam_fx(p - up, 0.4, BRONZE, false)
	# 第二版：法相不再复制主角的皮肤（老的 faxiang.gd 不用了）；新东西的材质在 warm_nodes 里交出去


## 如来神掌（rulai_palm.gd，工作者 B）的几份材质：它自己交出来，hero_fx.warm 摆到镜头前
static func warm_nodes() -> Array:
	var out: Array = []
	if ResourceLoader.exists(RULAI_PATH):
		var s: Variant = load(RULAI_PATH)
		if s is GDScript and (s as GDScript).has_method("warm_nodes"):
			var ns: Variant = (s as GDScript).call("warm_nodes")
			if ns is Array:
				out.append_array(ns as Array)
	# 第二版：方块件（臂铠 / 念珠 / 巨掌）、贴花五种 mode（普通 / MultiMesh / 公告板）、掌印、气浪弧、法相材质
	out.append_array(FzFx.warm_nodes())
	out.append_array(FzBody.warm_nodes())
	out.append_array(FzFaxiang.warm_nodes())
	return out


## 头顶的佛印：一枚青铜卍（方块条拼的，公告板，不测深度 —— 隔着人也看得见，只在打出它的人这边画）
static func _mark_node(col: Color) -> MeshInstance3D:
	if not HeroFx.ok():
		return null
	var m := HeroFx._cached("fz_mark")
	if m == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var w := 0.1
		var l := 0.32
		var h := 0.19
		var tint := Color.WHITE
		HeroFx.add_box(st, Vector3.ZERO, Vector3(w, l * 2.0 + w, w), Basis.IDENTITY, tint)
		HeroFx.add_box(st, Vector3.ZERO, Vector3(l * 2.0 + w, w, w), Basis.IDENTITY, tint)
		# 卍：上臂往左拐、左臂往下、下臂往右、右臂往上
		HeroFx.add_box(st, Vector3(-h * 0.5, l, 0.0), Vector3(h + w, w, w), Basis.IDENTITY, tint)
		HeroFx.add_box(st, Vector3(-l, -h * 0.5, 0.0), Vector3(w, h + w, w), Basis.IDENTITY, tint)
		HeroFx.add_box(st, Vector3(h * 0.5, -l, 0.0), Vector3(h + w, w, w), Basis.IDENTITY, tint)
		HeroFx.add_box(st, Vector3(l, h * 0.5, 0.0), Vector3(w, h + w, w), Basis.IDENTITY, tint)
		m = HeroFx._keep("fz_mark", st.commit())
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	mat.render_priority = 2
	mat.albedo_color = Color(Color(1.0, 0.92, 0.7).lerp(col, 0.45), 0.95)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	return mi
