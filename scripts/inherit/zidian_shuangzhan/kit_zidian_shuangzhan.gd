extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「紫电双斩」的技能脚本（2026-12-02，灵阶 · 武；设计 _tasks/inherit/zidian_shuangzhan/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 ZidianShuangzhanKit），air_melee._layer_moves = def_zidian_shuangzhan.DEF.moves。
##
## 换 M1（framework.md 第十二节）：m1_chain() = 双刀六斩 zs22_a1~a6（觉醒 b1~b6），走拳脚判定；m1_press() 只记「这一刀里第一次按」的时刻、返回 false。
## 电闪节拍（3C）：每一刀判定后 beat 秒是节拍点（刀身一闪 + 叮 + 节拍环收到键边），第一次按下落在 ±0.06 秒（紫电缠身 ±0.1）里 = 完美斩：
##   这一刀打中了才算 —— 下一刀开始时把 air._atk 换成一份 dmg × 1.25 的拷贝、雷印 +1、刀上炸樱粉电花、很小的推镜；
##   早按 / 晚按照常接（不罚），只是不算完美、连续完美数清零；连着完美 3 刀以上，第六刀开始时穿过对手（雷闪终）。
## 雷印（0~5，腰后的菱形，FX_MARKS 同步给对手看）：E 花 2 折返、Z 每枚 +0.08（≤2 枚）、R 每枚多一刀；12 秒没攒散一枚。
##   E 雷步     0.15 前摇 → 按位置冲 9 米（撞墙停）：线上 0.5（对真人硬直 0.25）；路上留残雷线（锯齿雷棒），0.75 秒后炸 1.3 米内 0.3；印 ≥ 2 折返 +0.4
##   Z 交叉斩   0.25 前摇 → X 形双月牙 16 米 / 40 米每秒：X 的两条斜臂（宽 0.5）+ 中心 0.8 米判定，左右上下是空的；0.75 + 0.08 × 印
##   Q 紫电缠身 2.5 秒：节拍窗口 ±0.1、完美斩跳电（6 米内另一个人，没有就打砍的那个，0.1，chip 不打断）、移速 ×1.15、第 17 位
##   R 紫电千斩 0.4 前摇（目标脚下锯齿预警环）→ 目标不在 10 米内落空；否则绕着他瞬移斩 3 + 印数刀（各 0.1）+ 交叉 0.3、印清零（镜头 follow 目标）
##   觉醒：雷霆步（三段各 0.4、各留残雷线 0.15）· 十字雷狱（X 停下处留十字雷场 1.5 秒、每 0.5 秒 0.2）· 极（4 秒每刀都算完美、电弧 0.15）·
##         万雷归一（终结：人化白雷消失 + 隐身位，乌云跟着目标、1.2 秒 12 道白雷 chip 0.1 → 交叉巨斩 0.9 + 0.1 × 印，放完 finish_all）
## 延时的判定都走 _after（认 _gen；战斗时钟）。号段 1660~1689（inherit_defs.fx_range，名录下标定死）。故意不写 class_name。

const Def := preload("res://scripts/inherit/zidian_shuangzhan/def_zidian_shuangzhan.gd")
const Look := preload("res://scripts/inherit/zidian_shuangzhan/look_zidian_shuangzhan.gd")
const ZsFx := preload("res://scripts/inherit/zidian_shuangzhan/zs_fx.gd")
const ZsBlades := preload("res://scripts/inherit/zidian_shuangzhan/zs_blades.gd")
const ZsBeat := preload("res://scripts/inherit/zidian_shuangzhan/zs_beat.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1660
const FX_EAT := FX0 + 0          # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1          # 传承结束：pos 人
const FX_SLASH := FX0 + 2        # M1 一刀：pos 刀光圆心 / dir 朝向 / roll 段 + 10 × 左右（0 左 1 右）+ 100 × 完美 + 1000 × 觉醒
const FX_PERFECT := FX0 + 3      # 完美斩电花：pos 刀 / roll 雷印数 + 1000 × 觉醒
const FX_MARKS := FX0 + 4        # 雷印数变了：pos 人 / roll 印数 + 1000 × 觉醒
const FX_STEP := FX0 + 5         # 雷步拖尾：pos 起点 / dir 终点 − 起点 / roll 1 = 折返 + 1000 × 觉醒
const FX_STEP_BURST := FX0 + 6   # 残雷线炸：pos 起点 / dir 终点 − 起点 / roll 1000 × 觉醒
const FX_CROSS := FX0 + 7        # X 刀光：pos 出手点 / dir 方向 / roll 射程 + 1000 × 觉醒
const FX_AURA := FX0 + 8         # 紫电缠身开：pos 人 / roll 秒 + 1000 × 觉醒
const FX_ARC := FX0 + 9          # 完美斩跳电：pos 起点 / dir 终点 − 起点
const FX_FLURRY_WARN := FX0 + 10 # 千斩预警：pos 目标脚下 / roll 半径
const FX_FLURRY := FX0 + 11      # 千斩收尾交叉：pos 目标 / dir 朝向 / roll 刀数
const FX_AWK := FX0 + 12         # 觉醒开场：pos 人 / roll 半径
const FX_FIN_STORM := FX0 + 13   # 终结乌云：pos 云下的地面点 / roll 秒
const FX_FIN_CROSS := FX0 + 14   # 终结交叉巨斩：pos 落点 / dir 朝向 / roll 半径
const FX_RLINE := FX0 + 15       # 残雷线出现：pos 起点 / dir 终点 − 起点 / roll 1000 × 觉醒
const FX_FIELD := FX0 + 16       # 十字雷场：pos 场心 / dir 朝向 / roll 长度
const FX_FIELD_TICK := FX0 + 17  # 雷场跳一下：同上
const FX_FLURRY_CUT := FX0 + 18  # 千斩一刀：pos 旧位置 / dir 新位置 − 旧位置 / roll 1000 × 觉醒
const FX_FIN_BOLT := FX0 + 19    # 终结一道白雷：pos 落点
const FX_FLASH := FX0 + 20       # 雷闪终穿身：pos 起点 / dir 终点 − 起点
const FX_Z_AIM := FX0 + 21       # 交叉斩按下：锁定的方向预告线：pos 起点 / dir 方向 / roll 射程 + 1000 × 觉醒

## 每招 [平时, 觉醒] 的招式 id
const MV := [["zs22_e", "zs22_ae"], ["zs22_z", "zs22_az"], ["zs22_q", "zs22_aq"], ["zs22_r", "zs22_ar"]]
const M1 := ["zs22_a1", "zs22_a2", "zs22_a3", "zs22_a4", "zs22_a5", "zs22_a6"]
const M1_AW := ["zs22_b1", "zs22_b2", "zs22_b3", "zs22_b4", "zs22_b5", "zs22_b6"]
const M1_U := [0.35, 0.35, 0.4, 0.4, 0.5, 0.9]          # 走查对数用（和 def 一致）
const M1_LR := [1, 0, 1, 0, 1, 0]                       # 哪只手砍（1 左 0 右；第六刀双刀）

# ---- 节拍 / 雷印 ----
const PERFECT_K := 1.25
const WIN := 0.06
const WIN_Q := 0.1
const MARK_MAX := 5
const MARK_DECAY := 12.0
const STREAK_FLASH := 3
const FLASH_PAST := 3.6          # 雷闪终穿到对手身后多远
# ---- E 雷步 / 雷霆步 ----
const E_LEN := 9.0
const E_DUR := 0.15
const E_U := 0.5
const E_W := 1.5
const E_BACK_U := 0.4
const E_BACK_GAP := 0.1
const LINE_U := 0.3
const LINE_T := 0.75
const LINE_W := 1.3
const AE_U := 0.4
const AE_LINE_U := 0.15         # 觉醒三道残雷线每道（三段 0.4 + 三线 0.15 = 1.65，压在灵阶觉醒线 1.68 下）
const AE_N := 3
const AE_GAP := 0.12
# ---- Z 交叉斩 / 十字雷狱 ----
const Z_U := 0.75
const Z_PER := 0.08
const Z_MAXM := 2
const Z_REACH := 16.0
const Z_SPEED := 40.0
const Z_R := 2.2
const Z_W := 0.5
const Z_CORE := 0.8
const AZ_LEN := 8.0
const AZ_T := 1.5
const AZ_TICK := 0.5
const AZ_U := 0.2
const AZ_W := 0.9
# ---- Q 紫电缠身 ----
const Q_DUR := 2.5
const AQ_DUR := 4.0
const Q_ARC_R := 6.0
const Q_ARC_U := 0.1
const AQ_ARC_U := 0.15
const Q_MOVE := 1.15
# ---- R 紫电千斩 ----
const R_RANGE := 10.0
const R_U := 0.1
const R_N := 3
const R_FIN_U := 0.3
const R_GAP := 0.085
const R_RING := 2.3
# ---- 终结 万雷归一 ----
const F_RANGE := 22.0
const F_STORM := 1.2
const F_BOLTS := 12
const F_BOLT_U := 0.1
const F_U := 0.9
const F_PER := 0.1
const F_R := 5.0
const F_CLOUD_H := 6.5
const F_CLOUD_R := 4.5
const F_TRACK := 3.5
const F_AHEAD := 8.0
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var _marks := 0
var _mark_t := 0.0
var _press_id := ""          # 这一刀里已经按过（只认第一次按）
var _cut_hit := false        # 这一刀打中没有
var _perf_next := false      # 下一刀吃完美加成
var _perf_cut := false       # 这一刀是完美加成的
var _streak := 0
var _ding_id := ""           # 这一刀的「叮」放过没有
# 节拍的真实时钟（2026-12-03 低帧率判错修的，DESIGN 第十六节）：按键和节拍点都换算成真实时刻（Time.get_ticks_usec）再比，不按「这一帧处理到它时」的招式时间。
# 每帧（_tick，在 air.tick 之后）记一个锚点：真实时刻 / 招式时间 / 招式时间每真实秒走多少（量出来的：低于 30 帧时 Combat.cdt 每帧封顶 1/30，招式时间比真实时间慢）；
# 节拍点被跨过的那一帧按两个锚点插值出它的真实时刻。顿帧（招式时间没动）时锚点照样往后挪 —— 节拍点跟着往后推，和原来按招式时间走一致。
var _bk_id := ""
var _bk_us := 0
var _bk_t := 0.0
var _bk_rate := 1.0
var _bk_beat_us := -1
# 招式时间每真实秒走多少：拿 air._clock（战斗时钟，和招式时间同一个 cdt 推进）对真实时间、约 0.4 秒的滑动平均量 ——
# 逐帧量很抖（Godot 的 delta 是平滑过的，真实帧间隔在抖，60 帧时一帧一帧算出来能差一倍）；顿帧那几帧不算
const RATE_TAU := 0.4
var _rc_us := -1
var _rc_c := 0.0
var _rc_sum_c := 0.0
var _rc_sum_s := 0.0
var _aura_t := 0.0
var _aura_aw := false
var _flash_t := 0.0
var _dash: Dictionary = {}
var _dash_plan: Dictionary = {}
var _xws: Array = []         # 在飞的 X 刀光（判定）
var _fields: Array = []      # 十字雷场
var _flurry: Dictionary = {}
var _fin: Dictionary = {}
var _evs: Array = []
var _beat: Node = null
var _hidden := false
var _z_dir := Vector3.ZERO     # 交叉斩按下那一刻锁的方向（联机里对面的木偶落后，出手那一下再瞄会把闪开的人也瞄回来）


# ---------- 换 M1 ----------

func m1_chain() -> Array:
	if not _fruit_on():
		return []
	return M1_AW if _look_aw() else M1


func _is_m1(id: String) -> bool:
	return id.begins_with("zs22_a") or id.begins_with("zs22_b")


func _m1_step(id: String) -> int:
	var i := M1.find(id)
	return i if i >= 0 else M1_AW.find(id)


## 这一刀的节拍点（招式时间，秒）；没有 = -1
func _beat_at(id: String) -> float:
	var mv: Dictionary = player.air._mv(id)
	if not mv.has("beat"):
		return -1.0
	return float(mv["hit"]) + float(mv["beat"])


func _win() -> float:
	return WIN_Q if _aura_t > 0.0 else WIN


## 这一刀的节拍点离 now_us 这一刻差多少真实秒（负 = 还没到；没有节拍点 = INF）
func _beat_off_real(now_us: int) -> float:
	var air := player.air
	if air.state != air.A.ATTACK or not _is_m1(air.move_id):
		return INF
	var bt := _beat_at(air.move_id)
	if bt < 0.0:
		return INF
	if _bk_id == air.move_id and _bk_beat_us >= 0:
		return float(now_us - _bk_beat_us) * 1e-6
	var a_us := _bk_us
	var a_t := _bk_t
	if _bk_id != air.move_id:
		a_us = now_us      # 这一刀还没走过一帧：就按这会儿的招式时间
		a_t = float(air._t)
	var beat_us := float(a_us) + (bt - a_t) / maxf(_bk_rate, 0.05) * 1e6
	return (float(now_us) - beat_us) * 1e-6


## 离这一刀的节拍点还有几真实秒（走查 / 双开剧本按节拍按键用；没有 = INF）
func beat_left_real() -> float:
	var o := _beat_off_real(Time.get_ticks_usec())
	return INF if o == INF else -o


## 每帧在 air.tick 之后：量战斗时钟走多快、更新节拍的真实时钟锚点
func _beat_clock(_dt: float) -> void:
	var air := player.air
	var now := Time.get_ticks_usec()
	var c := float(air._clock)
	if _rc_us >= 0:
		var ds := float(now - _rc_us) * 1e-6
		var dc := c - _rc_c
		if ds > 0.0 and dc > 0.0 and ds < 0.5 and Combat.time_scale() >= 0.999:
			var k := exp(-ds / RATE_TAU)
			_rc_sum_c = _rc_sum_c * k + dc
			_rc_sum_s = _rc_sum_s * k + ds
			if _rc_sum_s > 0.05:
				_bk_rate = clampf(_rc_sum_c / _rc_sum_s, 0.05, 4.0)
	_rc_us = now
	_rc_c = c
	if not _fruit_on() or air.state != air.A.ATTACK or not _is_m1(air.move_id):
		_bk_id = ""
		return
	var t := float(air._t)
	if _bk_id != air.move_id or t < _bk_t - 1e-4:      # 换了一刀 / 同一招重新起（招式时间倒回去）
		_bk_id = air.move_id
		_bk_us = now
		_bk_t = t
		_bk_beat_us = -1
		return
	var dus := now - _bk_us
	if t > _bk_t + 1e-6 and dus > 0:
		var bt := _beat_at(air.move_id)
		if _bk_beat_us < 0 and bt > 0.0 and _bk_t < bt and t >= bt:
			# 这一帧跨过了节拍点：在上一帧和这一帧的真实时刻之间按招式时间线性插值
			_bk_beat_us = _bk_us + int((bt - _bk_t) / (t - _bk_t) * float(dus))
	# 顿帧（招式时间没动）：锚点照样挪到现在 —— 预报的节拍点跟着往后推
	_bk_us = now
	_bk_t = t


## 每按一下「攻」：只记这一刀里的第一次按（早按 / 晚按照常接，连按也只认第一下），返回 false（连段照常出）
func m1_press() -> bool:
	var air := player.air
	if not _fruit_on() or air.state != air.A.ATTACK or not _is_m1(air.move_id) or _press_id == air.move_id:
		return false
	_press_id = air.move_id
	var bt := _beat_at(air.move_id)
	if bt < 0.0:
		return false
	# 按键那一刻的真实时刻 − 节拍点的真实时刻（秒；负 = 早）。窗口照旧是招式时间里的 ±0.06：慢动作（Engine.time_scale）时按比例放宽，
	# 帧率封顶带来的变慢不算进去 —— 早 0.1 秒按，60 帧、24 帧、20 帧都是早 0.1 秒
	var off := _beat_off_real(Time.get_ticks_usec()) * Engine.time_scale
	stat["beat_off"] = off
	if absf(off) <= _win():
		_on_perfect(false)
	else:
		_streak = 0
		_st("beat_miss", 1)
		if _beat != null and is_instance_valid(_beat):
			_beat.call("burst", false)
	return false


## 完美斩：auto = 紫电缠身·极（每刀都算）
func _on_perfect(auto: bool) -> void:
	var aw := _look_aw()
	if _beat != null and is_instance_valid(_beat):
		_beat.call("burst", true)
	if not _cut_hit:
		_st("perfect_air", 1)      # 对着空气按准了：有提示、不给加成（雷印要砍在人身上才攒）
		Sfx.play("perfect", -12.0, 1.6)
		return
	_perf_next = true
	_streak += 1
	_mark_set(_marks + 1)
	_st("perfect_auto" if auto else "perfect", 1)
	var b := _body()
	var lr: int = M1_LR[maxi(_m1_step(player.air.move_id), 0)]
	var tip: Vector3 = b.call("tip_pos", 1 if lr == 1 else 0) if b != null else player.center()
	if b != null:
		b.call("flash", 1.3)
	ZsFx.perfect_burst(tip, aw, _streak >= STREAK_FLASH)
	HeroFx.send(player, FX_PERFECT, tip, Vector3.UP, float(_marks) + (1000.0 if aw else 0.0))
	Sfx.play("perfect", -7.0, 1.5 + 0.06 * float(mini(_streak, 5)))
	var cam: Node = player.cam
	if cam != null and not auto:
		cam.call("fov_punch", -2.0)
		cam.call("kick_rush", 0.25)
	if _aura_t > 0.0:
		_aura_arc(tip)


## 节拍环要的：这会儿在 M1 连段里、离节拍点还有几秒
func beat_info() -> Dictionary:
	var air := player.air
	if not _fruit_on() or air.state != air.A.ATTACK or not _is_m1(air.move_id):
		return {"on": false}
	var mv: Dictionary = air._mv(air.move_id)
	if not mv.has("beat"):
		return {"on": false}
	var hit_t := float(mv["hit"])
	var t := float(air._t)
	if t < hit_t:
		return {"on": false}
	var left := hit_t + float(mv["beat"]) - t
	if left < -_win() - 0.03 or _press_id == air.move_id:
		return {"on": false}
	return {"on": true, "left": left, "lead": float(mv["beat"]), "win": _win(), "aw": _look_aw()}


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _flurry.is_empty() or not _fin.is_empty() or not _dash.is_empty():
		return false
	var air := player.air
	var id := str(MV[i][1 if aw else 0])
	if i == 3 and not aw:
		var t := air.pick_target()
		if t == null or Proj.aim_of(t).distance_to(player.center()) - Proj.body_r(t) > R_RANGE + 4.0:
			var nt := _nearest_foe(player.center(), R_RANGE + 4.0)
			t = nt if nt != null else t
		return air.kit_move(id, t, false, t == null)
	return air.kit_move(id, air.pick_target(), false, true)


func move_k() -> float:
	return Q_MOVE if _aura_t > 0.0 else 1.0


func net_bits() -> int:
	var b := 0
	if _aura_t > 0.0:
		b |= FORM_FLAG
	if _hidden:
		b |= STEALTH_FLAG
	return b


func btn_text(id: String) -> String:
	return "斩" if id == "attack" and _fruit_on() else ""


## 3C 软镜头：M1 连段里贴近一点（看清刀）；千斩 / 终结时取景中心交给目标；雷闪终 fov 一冲
func cam_req() -> Dictionary:
	if not _flurry.is_empty():
		var ft: Node3D = (_flurry["wr"] as WeakRef).get_ref() as Node3D
		if ft != null and is_instance_valid(ft):
			return {"follow": ft, "dist": 1.2, "rate": 7.0}
	if not _fin.is_empty():
		var nt: Node3D = (_fin["wr"] as WeakRef).get_ref() as Node3D if _fin["wr"] != null else null
		if nt != null and is_instance_valid(nt):
			return {"follow": nt, "dist": 1.5, "height": 2.2, "pitch": 0.14, "rate": 3.0}
		return {"dist": 1.5, "height": 2.2, "pitch": 0.14, "rate": 3.0}
	var d := {}
	var air := player.air
	if air.state == air.A.ATTACK and _is_m1(air.move_id):
		d["dist"] = 0.88
		d["rate"] = 5.0
	if _flash_t > 0.0:
		d["fov"] = 8.0
		d["rate"] = 12.0
	return d


func _layer_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	var aw := move_aw(id)
	if tag == "m1":
		if phase == "start":
			_m1_start(id, aw)
		elif phase == "hit":
			_m1_hit(id, aw, data)
		return
	if phase == "start":
		_on_start(tag, id, aw)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_hit(aw)
		"awk":
			_awk_hit()
		"e":
			_e(id == "zs22_ae")
		"z":
			_z(id == "zs22_az")
		"q":
			_q(id == "zs22_aq")
		"r":
			if id == "zs22_ar":
				_fin_go()
			else:
				_r()


# ---------- M1 紫电六斩 ----------

func _m1_start(id: String, aw: bool) -> void:
	var step := _m1_step(id)
	_cut_hit = false
	_ding_id = ""
	_perf_cut = false
	var b := _body()
	if b != null:
		b.call("grip", true)
	if step == 0:
		_streak = 0
	if _perf_next:
		_perf_next = false
		_perf_cut = true
		var a: Dictionary = (player.air._atk as Dictionary).duplicate()
		a["dmg"] = float(a["dmg"]) * PERFECT_K
		player.air._atk = a
		_st("perfect_applied", 1)
	if step == 5 and _streak >= STREAK_FLASH:
		_thunder_flash(aw)


func _swing_for(step: int, fwd: Vector3) -> Vector3:
	var right := fwd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	match step:
		0:
			return (-right + Vector3.UP * -0.25).normalized()
		1:
			return (right + Vector3.UP * -0.2).normalized()
		2:
			return (right * 0.25 + Vector3.UP).normalized()
		3:
			return (right + Vector3.UP * 0.1).normalized()
		4:
			return (-right * 0.2 - Vector3.UP).normalized()
	return right


func _m1_hit(id: String, aw: bool, data: Dictionary) -> void:
	var step := maxi(_m1_step(id), 0)
	_cut_hit = bool(data.get("hit", false))
	var fwd: Vector3 = player.air._fwd()
	var c := player.center() + fwd * 1.3
	var swing := _swing_for(step, fwd)
	ZsFx.m1_slash(c, fwd, step, aw)
	HeroFx.send(player, FX_SLASH, c, fwd, float(step) + 10.0 * float(M1_LR[step]) + (100.0 if _perf_cut else 0.0) + (1000.0 if aw else 0.0))
	if _cut_hit:
		var pos: Vector3 = data.get("pos", c + fwd)
		ZsFx.cut_hit(pos, swing, fwd, aw, step == 5 or _perf_cut)
		if _perf_cut:
			Vfx.line_sparks(pos, Vector3.UP, ZsFx.SAKURA, 6 if Vfx.lite else 10, 6.0, 140.0, 0.3)
		_st("m1_hits", 1)
	Sfx.play("blade_cut" if _cut_hit else "swing", -9.0 if step < 5 else -5.0, 1.15 + 0.06 * float(step))
	if aw and _cut_hit:
		var b := _body()
		if b != null:
			ZsFx.bolt(b.call("tip_pos", 0), data.get("pos", c + fwd), aw, 0.07, 0.16, 3)
	if _aura_aw and _aura_t > 0.0 and _cut_hit:
		_on_perfect(true)


## 雷闪终：第六刀开始时整个人化一道雷穿到对手身后（再回身交叉一斩：对手往原来那边飞）
func _thunder_flash(aw: bool) -> void:
	var t: Node3D = player.air.target
	if t == null or not Proj.alive(t) or bool(player.air._duel(t)):
		return      # 2026-12-11 真人斗法里普攻不瞬移：第六刀当面斩
	var tc := Proj.aim_of(t)
	var c0 := player.center()
	var d := Vector3(tc.x - c0.x, 0.0, tc.z - c0.z)
	if d.length_squared() < 0.01:
		d = player.air._fwd()
		d.y = 0.0
	d = d.normalized()
	var want := tc + d * FLASH_PAST - Vector3(0.0, 0.95, 0.0)
	var to: Vector3 = player.air.safe_spot(tc, want)
	if to == Vector3.INF:
		return
	var old := player.global_position
	Vfx.body_ghost(player.visual, ZsFx.main(aw), 0.25, 0.2)
	player.global_position = to
	player.velocity = Vector3.ZERO
	if player.cam != null and player.cam.has_method("warp_follow"):
		player.cam.call("warp_follow", old - to)
	var back := -d
	player.face_now(atan2(-back.x, -back.z))
	player.air.face_yaw = atan2(-back.x, -back.z)
	player.air.has_face = true
	var c1 := player.center()
	ZsFx.step_trail(c0, c1, aw)
	ZsFx.perfect_burst(tc, aw, true)
	HeroFx.send(player, FX_FLASH, c0, c1 - c0, 1000.0 if aw else 0.0)
	_flash_t = 0.3
	Sfx.play("thunder", -8.0, 1.6)
	Sfx.play("blade_draw", -6.0, 1.3)
	stat["flash_dist"] = old.distance_to(to)
	_st("thunder_flash", 1)


# ---------- 起手画面 ----------

func _on_start(tag: String, id: String, aw: bool) -> void:
	var b := _body()
	if b != null:
		b.call("grip", true)
	var c := player.center()
	match tag:
		"e":
			QiFx.wave(c, 2.6, ZsFx.main(aw), 0.18, true, 0.04)
			if b != null:
				ZsFx.bolt(b.call("tip_pos", 0), b.call("tip_pos", 1), aw, 0.07, 0.15, 3)
			Sfx.play("blade_draw", -9.0, 1.35)
		"z":
			_z_dir = aim_dir(player.air.target)
			ZsFx.aim_line(c + _z_dir * 1.0, _z_dir, Z_REACH, aw, 0.25)
			HeroFx.send(player, FX_Z_AIM, c + _z_dir * 1.0, _z_dir, Z_REACH + (1000.0 if aw else 0.0))
			QiFx.wave(c, 3.2, ZsFx.main(aw), 0.25, true, 0.045)
			for k in 3:
				var dv := Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1)).normalized()
				ZsFx.bolt(c + dv * 2.4, c + player.air._fwd() * 0.4, aw, 0.06, 0.2, 3)
			Sfx.play("blade_draw", -7.0, 1.1)
		"q":
			Sfx.play("blade_draw", -9.0, 0.9)
		"r":
			if id == "zs22_r":
				var t := _r_target()
				if t != null:
					var tc := Proj.aim_of(t)
					var g := Vector3(tc.x, maxf(floor_y(tc), tc.y - 1.3), tc.z)
					ZsFx.warn_ring(g, 1.9, 0.4, false)
					HeroFx.send(player, FX_FLURRY_WARN, g, Vector3.UP, 1.9)
				QiFx.wave(c, 3.6, ZsFx.main(false), 0.28, true, 0.05)
				if b != null:
					for i in 2:
						ZsFx.bolt(b.call("tip_pos", i), b.call("tip_pos", i) + Vector3.UP * 1.6, false, 0.07, 0.2, 3)
				Sfx.play("thunder", -12.0, 1.3)
			else:
				QiFx.wave(c, 4.5, ZsFx.main(true), 0.3, true, 0.05)
				Sfx.play("thunder", -9.0, 0.9)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var b := _body()
	var ps: Array = []
	for i in 2:
		ps.append(b.call("base_pos", i) if b != null else player.center())
	_eat_fx(player.center(), ps, aw)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(c: Vector3, hands: Array, aw: bool) -> void:
	if not ZsFx.ok():
		return
	for p: Vector3 in hands:
		ZsFx.sky_bolt(p + Vector3(randf_range(-1.5, 1.5), 9.0, randf_range(-1.5, 1.5)), p, aw, 0.16)
		ZsFx.perfect_burst(p, aw)
	QiFx.wave(c, 4.0, ZsFx.main(aw), 0.32, false, 0.04)
	Sfx.play("thunder", -8.0, 1.2)
	Sfx.play("blade_draw", -6.0, 1.0)


## 登场演出里的特效（def.cine_fx 指名；cine 没演时是 null）
func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("flash", 1.2)
		b.call("grip", true)
	var ps: Array = []
	for i in 2:
		ps.append(b.call("base_pos", i) if b != null else player.center())
	_eat_fx(player.center(), ps, _look_aw())


func _awk_hit() -> void:
	var c := player.center()
	_mark_set(MARK_MAX)
	var g := Vector3(c.x, maxf(floor_y(c), c.y - 3.0), c.z)
	_awk_fx(c, g, AWK_R)
	HeroFx.send(player, FX_AWK, g, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	_cam(0.22, 5.0, 0.0)


static func _awk_fx(c: Vector3, g: Vector3, r: float) -> void:
	if not ZsFx.ok():
		return
	var n := 6 if Vfx.lite else 9
	for i in n:
		var a := TAU * float(i) / float(n)
		var p := g + Vector3(cos(a), 0.0, sin(a)) * r * 0.8 + Vector3.UP * 0.2
		ZsFx.sky_bolt(p + Vector3(randf_range(-1.0, 1.0), 11.0, randf_range(-1.0, 1.0)), p, true, 0.17)
	QiFx.wave(g + Vector3.UP * 0.3, r, ZsFx.main(true), 0.36, false, 0.05)
	CgFx.ring_warp(g + Vector3.UP * 0.2, Vector3.UP, r * 0.85, ZsFx.main(true), 0.4, 0.06)
	ZsFx.perfect_burst(c, true, true)
	Sfx.play("thunder", -4.0, 1.0)


# ---------- E 雷步 / 雷霆步 ----------

func _e(aw: bool) -> void:
	var back := false
	if not aw and _marks >= 2:
		_mark_set(_marks - 2)
		back = true
		_st("e_back", 1)
	_dash_plan = {"left": AE_N - 1 if aw else 0, "back": back, "aw": aw}
	_dash_begin(_dash_dir(), AE_U if aw else E_U, aw, false)
	_st("e_cast", 1)


func _dash_dir() -> Vector3:
	var t: Node3D = player.air.target
	var d := aim_dir(t if t != null and Proj.alive(t) else null)
	if t == null or not Proj.alive(t):
		var iv := stick()
		if iv.length() > 0.3:
			d = stick_dir(false)
	return d.normalized() if d.length_squared() > 1e-4 else player.air._fwd()


func _dash_begin(dir: Vector3, u: float, aw: bool, is_back: bool) -> void:
	var c0 := player.center()
	var length := E_LEN
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(c0, c0 + dir * E_LEN, 1)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		length = maxf(c0.distance_to(hit["position"] as Vector3) - 0.8, 1.0)
	_dash = {"dir": dir, "t": 0.0, "dur": E_DUR * length / E_LEN, "len": length, "c0": c0, "p0": player.global_position,
		"hit": [], "u": u, "aw": aw, "back": is_back}
	Vfx.space_ring(c0, 1.2, ZsFx.main(aw), 0.25, 0.05)
	Vfx.glint(c0, Color.WHITE, 1.0)
	Sfx.play("inh_zidian_shuangzhan_sig", -1.0)


## 冲刺按位置走（起点 + 方向 × 已冲距离，起手时射线量好了撞墙前停的长度）：卡帧时物理补步不会冲过头；顿帧时 cdt ≈ 0 = 原地定格
func _dash_tick(cdt: float) -> void:
	var air := player.air
	var d: Dictionary = _dash
	var dir: Vector3 = d["dir"]
	var aw := bool(d["aw"])
	if air.state != air.A.ATTACK or not (air.move_id == "zs22_e" or air.move_id == "zs22_ae"):
		_dash_end(true)
		return
	d["t"] = float(d["t"]) + cdt
	var u := clampf(float(d["t"]) / maxf(float(d["dur"]), 0.01), 0.0, 1.0)
	var p: Vector3 = (d["p0"] as Vector3) + dir * float(d["len"]) * u
	p.y = maxf(p.y, floor_y(p) + 0.25)
	var c_prev := player.center()
	player.global_position = p
	player.velocity = Vector3.ZERO
	air.drive_vel = Vector3.ZERO
	air.face_yaw = atan2(-dir.x, -dir.z)
	air.has_face = true
	ZsFx.dash_ribbon(c_prev, player.center(), aw)
	# 线上的人：起点到现在位置这一段 E_W 米内（每人一次）
	var a: Vector3 = d["c0"]
	var b := player.center()
	for e: Node3D in _foes():
		if (d["hit"] as Array).has(e):
			continue
		if _seg_dist(Proj.aim_of(e), a, b) <= E_W + Proj.body_r(e):
			(d["hit"] as Array).append(e)
			var side := Vector3(dir.z, 0.0, -dir.x).normalized()
			if side.dot(Proj.aim_of(e) - b) < 0.0:
				side = -side
			# 对真人的硬直 0.25（短）：残雷线 0.55 秒后才炸，挨了穿身还来得及横移出 1.3 米 —— 「离开那条线」要真能做到
			if _strike(e, float(d["u"]), {"kb": 4.0, "stun": 0.45, "pstun": 0.25, "dir": (side + dir * 0.4 + Vector3.UP * 0.2).normalized()}):
				ZsFx.cut_hit(Proj.aim_of(e), dir, side, aw, false)
				_st("e_back_hits" if bool(d["back"]) else "e_hits", 1)
				Combat.hitstop(0.035)
	if u >= 1.0:
		_dash_end(false)


func _dash_end(cut: bool) -> void:
	var d: Dictionary = _dash
	_dash = {}
	var aw := bool(d["aw"])
	var c0: Vector3 = d["c0"]
	var c1 := player.center()
	player.air.drive_vel = Vector3.ZERO
	ZsFx.step_trail(c0, c1, aw)
	HeroFx.send(player, FX_STEP, c0, c1 - c0, (1.0 if bool(d["back"]) else 0.0) + (1000.0 if aw else 0.0))
	stat["e_len"] = c0.distance_to(c1)
	_cam(0.12, 4.0, 0.0)
	if not bool(d["back"]) and c0.distance_to(c1) > 1.0:
		# 残雷线：0.5 秒后炸
		ZsFx.rline(c0, c1, aw, LINE_T)
		HeroFx.send(player, FX_RLINE, c0, c1 - c0, 1000.0 if aw else 0.0)
		var lu := AE_LINE_U if aw else LINE_U
		_after(LINE_T, func() -> void: _line_burst(c0, c1, aw, lu))
	if cut:
		_dash_plan = {}
		return
	if bool(_dash_plan.get("back", false)):
		_dash_plan["back"] = false
		var bd := -(d["dir"] as Vector3)
		_after(E_BACK_GAP, func() -> void:
			if _dash.is_empty() and _fruit_on():
				_dash_begin(bd, E_BACK_U, aw, true))
	elif int(_dash_plan.get("left", 0)) > 0:
		_dash_plan["left"] = int(_dash_plan["left"]) - 1
		_after(AE_GAP, func() -> void:
			if _dash.is_empty() and _fruit_on():
				_dash_begin(_dash_dir(), AE_U, aw, false))


func _line_burst(a: Vector3, b: Vector3, aw: bool, u := LINE_U) -> void:
	ZsFx.rline_burst(a, b, aw)
	HeroFx.send(player, FX_STEP_BURST, a, b - a, 1000.0 if aw else 0.0)
	var n := 0
	for e: Node3D in _foes():
		if _seg_dist(Proj.aim_of(e), a, b) <= LINE_W + Proj.body_r(e):
			if _strike(e, u, {"kb": 3.0, "stun": 0.3, "pstun": 0.25, "dir": Vector3.UP}):
				n += 1
	_st("line_hits", n)
	_st("line_bursts", 1)


# ---------- Z 交叉斩 / 十字雷狱 ----------

func _z(aw: bool) -> void:
	var spend := mini(_marks, Z_MAXM)
	if spend > 0:
		_mark_set(_marks - spend)
	var dir := _z_dir if _z_dir.length_squared() > 0.5 else aim_dir(player.air.target)
	_z_dir = Vector3.ZERO
	var from := player.center() + dir * 0.8
	ZsFx.x_wave(from, dir, Z_REACH, Z_SPEED, aw, Z_R)
	HeroFx.send(player, FX_CROSS, from, dir, Z_REACH + (1000.0 if aw else 0.0))
	_xws.append({"from": from, "dir": dir, "t": 0.0, "hit": [], "u": Z_U + Z_PER * float(spend), "aw": aw, "first": Vector3.INF})
	Sfx.play("cut_burst", -5.0, 1.1)
	Sfx.play("elem_bolt_cast", -8.0, 0.97)
	_cam(0.14, 3.0, 0.0)
	stat["z_spend"] = spend
	_st("z_cast", 1)


## X 判定：pos 在 X 平面里的横 / 竖偏移（x 右、y 上）落在两条斜臂上（离对角线 ≤ Z_W）或中心 Z_CORE 内，且半径 ≤ Z_R
static func x_region(lat: float, up: float, br: float) -> bool:
	var r := Vector2(lat, up).length()
	if r > Z_R + br:
		return false
	if r <= Z_CORE + br:
		return true
	var dd := minf(absf(lat - up), absf(lat + up)) * 0.7071
	return dd <= Z_W + br * 0.6


func _xw_tick(cdt: float) -> void:
	for k in range(_xws.size() - 1, -1, -1):
		var w: Dictionary = _xws[k]
		var t0 := float(w["t"])
		w["t"] = t0 + cdt
		var from: Vector3 = w["from"]
		var dir: Vector3 = w["dir"]
		var d0 := t0 * Z_SPEED
		var d1 := minf(float(w["t"]) * Z_SPEED, Z_REACH)
		var right := dir.cross(Vector3.UP)
		right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
		var up := right.cross(dir).normalized()
		for e: Node3D in _foes():
			if (w["hit"] as Array).has(e):
				continue
			var rel := Proj.aim_of(e) - from
			var along := rel.dot(dir)
			if along < d0 - 1.4 or along > d1 + 0.4:
				continue
			var lat := rel - dir * along
			if not x_region(lat.dot(right), lat.dot(up), Proj.body_r(e)):
				_st("z_gap", 1)
				continue
			(w["hit"] as Array).append(e)
			if _strike(e, float(w["u"]), {"kb": 8.0, "stun": 0.55, "pstun": 0.42, "dir": (dir + Vector3.UP * 0.15).normalized()}):
				ZsFx.x_hit(Proj.aim_of(e), dir, bool(w["aw"]))
				if (w["first"] as Vector3) == Vector3.INF:
					w["first"] = Proj.aim_of(e)
				Combat.hitstop(0.05)
				_cam(0.16, 0.0, 0.15)
				stat["z_last_u"] = float(w["u"])
				_st("z_hits", 1)
		if d1 >= Z_REACH:
			_xws.remove_at(k)
			var endp: Vector3 = w["first"] if (w["first"] as Vector3) != Vector3.INF else from + dir * Z_REACH
			if (w["first"] as Vector3) == Vector3.INF:
				ZsFx.x_hit(endp, dir, bool(w["aw"]))
			if bool(w["aw"]):
				_field_begin(endp - Vector3.UP * 0.9, dir)


func _field_begin(g: Vector3, dir: Vector3) -> void:
	ZsFx.cross_field(g, dir, AZ_LEN, AZ_T, true)
	HeroFx.send(player, FX_FIELD, g, dir, AZ_LEN)
	_fields.append({"g": g, "dir": dir, "t": 0.0, "n": 0})
	_st("field", 1)


func _field_tick(cdt: float) -> void:
	for k in range(_fields.size() - 1, -1, -1):
		var f: Dictionary = _fields[k]
		f["t"] = float(f["t"]) + cdt
		var due := int(float(f["t"]) / AZ_TICK)
		while int(f["n"]) < due and int(f["n"]) < int(AZ_T / AZ_TICK):
			f["n"] = int(f["n"]) + 1
			_field_hit(f)
		if float(f["t"]) >= AZ_T:
			_fields.remove_at(k)


func _field_hit(f: Dictionary) -> void:
	var g: Vector3 = f["g"]
	var dir: Vector3 = f["dir"]
	ZsFx.field_tick(g, dir, AZ_LEN, true)
	HeroFx.send(player, FX_FIELD_TICK, g, dir, AZ_LEN)
	var fl := Vector3(dir.x, 0.0, dir.z).normalized()
	for e: Node3D in _foes():
		var p := Proj.aim_of(e)
		if absf(p.y - g.y) > 2.2:
			continue
		var rel := Vector3(p.x - g.x, 0.0, p.z - g.z)
		var on := false
		for sgn: float in [1.0, -1.0]:
			var d := fl.rotated(Vector3.UP, sgn * PI * 0.25)
			var along := rel.dot(d)
			if absf(along) <= AZ_LEN * 0.5 + Proj.body_r(e) and (rel - d * along).length() <= AZ_W + Proj.body_r(e):
				on = true
		if on and _strike(e, AZ_U, {"kb": 1.5, "stun": 0.3, "pstun": 0.22, "dir": Vector3.UP}):
			_st("field_hits", 1)


# ---------- Q 紫电缠身 ----------

func _q(aw: bool) -> void:
	_aura_t = AQ_DUR if aw else Q_DUR
	_aura_aw = aw
	var b := _body()
	if b != null:
		b.call("aura", true)
		b.call("flash", 1.4)
	var c := player.center()
	_aura_fx(c, aw)
	HeroFx.send(player, FX_AURA, c, Vector3.UP, _aura_t + (1000.0 if aw else 0.0))
	_cam(0.1, 3.0, 0.0)
	_st("q_cast", 1)


static func _aura_fx(c: Vector3, aw: bool) -> void:
	if not ZsFx.ok():
		return
	ZsFx.sky_bolt(c + Vector3(0.3, 10.0, 0.2), c + Vector3.UP * 1.1, aw, 0.2)
	QiFx.wave(c, 4.5, ZsFx.main(aw), 0.32, false, 0.045)
	CgFx.ring_warp(c - Vector3.UP * 0.5, Vector3.UP, 3.0, ZsFx.main(aw), 0.32, 0.05)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.3
		ZsFx.bolt(c, c + Vector3(cos(a), randf_range(-0.3, 0.6), sin(a)) * 2.4, aw, 0.07, 0.2, 3)
	Sfx.play("thunder", -8.0, 1.25)


## 完美斩跳电：6 米内最近的另一个人（没有就打砍的那个），chip 不打断
func _aura_arc(from: Vector3) -> void:
	var c := player.center()
	var t: Node3D = player.air.target
	var best: Node3D = null
	var bd := Q_ARC_R
	for e: Node3D in _foes():
		if e == t:
			continue
		var d := Proj.aim_of(e).distance_to(c) - Proj.body_r(e)
		if d <= bd:
			bd = d
			best = e
	if best == null and t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(c) - Proj.body_r(t) <= Q_ARC_R:
		best = t
	if best == null:
		return
	var to := Proj.aim_of(best)
	ZsFx.bolt(from, to, _aura_aw, 0.1, 0.22)
	Vfx.glint(to, Color.WHITE, 0.7)
	HeroFx.send(player, FX_ARC, from, to - from, 1000.0 if _aura_aw else 0.0)
	var info := {"dmg": units(AQ_ARC_U if _aura_aw else Q_ARC_U), "kb": 0.0, "stun": 0.0, "pstun": 0.0, "chip": true, "heavy": false,
		"launch": "", "dir": (to - c).normalized()}
	info["contact"] = to
	if _hit_one(best, info) >= 0:
		_st("arc_hits", 1)


# ---------- R 紫电千斩 ----------

func _r_target() -> Node3D:
	var t: Node3D = player.air.target
	if t != null and Proj.alive(t):
		return t
	return _nearest_foe(player.center(), R_RANGE + 4.0)


func _r() -> void:
	var t := _r_target()
	var c := player.center()
	if t == null or Proj.aim_of(t).distance_to(c) - Proj.body_r(t) > R_RANGE:
		_st("r_miss", 1)
		QiFx.wave(c, 3.0, ZsFx.main(false), 0.22, false, 0.03)
		_after(0.15, func() -> void: _end_move("zs22_r"))
		return
	var n := R_N + _marks
	stat["r_marks"] = _marks
	_mark_set(0)
	var tc := Proj.aim_of(t)
	var rel := Vector3(c.x - tc.x, 0.0, c.z - tc.z)
	var a0 := atan2(rel.z, rel.x) if rel.length_squared() > 0.01 else 0.0
	_flurry = {"wr": weakref(t), "n": n, "i": 0, "cd": 0.0, "a0": a0, "home": rel.normalized() if rel.length_squared() > 0.01 else -player.air._fwd(),
		"c0": c, "u": 0.0}
	_st("r_cast", 1)
	Sfx.play("thunder", -6.0, 1.4)


func _flurry_tick(cdt: float) -> void:
	var f: Dictionary = _flurry
	var t: Node3D = (f["wr"] as WeakRef).get_ref() as Node3D
	if t == null or not is_instance_valid(t) or not Proj.alive(t) or Proj.aim_of(t).distance_to(f["c0"] as Vector3) > R_RANGE + 8.0:
		stat["r_abort"] = "gone" if t == null or not is_instance_valid(t) else ("dead" if not Proj.alive(t) else "far %.1f" % Proj.aim_of(t).distance_to(f["c0"] as Vector3))
		stat["r_abort_i"] = int(f["i"])
		_flurry = {}
		_after(0.1, func() -> void: _end_move("zs22_r"))
		return
	player.air.drive_vel = Vector3.ZERO
	f["cd"] = float(f["cd"]) - cdt
	if float(f["cd"]) > 0.0:
		return
	f["cd"] = maxf(float(f["cd"]) + R_GAP, R_GAP * 0.35)      # 卡帧时下一刀提前补上（不会一帧砍好几刀）
	var i := int(f["i"])
	var tc := Proj.aim_of(t)
	if i < int(f["n"]):
		var ang := float(f["a0"]) + PI * 0.62 + float(i) * 2.39
		var want := tc + Vector3(cos(ang), 0.0, sin(ang)) * R_RING + Vector3(0.0, 0.25 * sin(float(i) * 1.7), 0.0) - Vector3(0.0, 0.95, 0.0)
		var c_old := player.center()
		_tele(tc, want, i % 3 == 0)
		var c_new := player.center()
		ZsFx.bolt(c_old, c_new, false, 0.08, 0.16, 4)
		HeroFx.send(player, FX_FLURRY_CUT, c_old, c_new - c_old, 0.0)
		var dv := (tc - c_new).normalized()
		var sw := dv.cross(Vector3.UP).normalized().rotated(dv, randf_range(-0.7, 0.7))
		ZsFx.cut_hit(tc, sw, dv, false, false)
		ZsFx.slash(c_new + dv * 0.4, dv, sw, 1.8, 140, false, 0.16)
		if _strike(t, R_U, {"kb": 0.6, "stun": 0.35, "pstun": 0.3, "dir": dv}):
			f["u"] = float(f["u"]) + R_U
			_st("r_cuts", 1)
		Sfx.play("blade_cut", -9.0, 1.3 + 0.04 * float(i))
		f["i"] = i + 1
		player.cam.call("add_trauma", 0.06)
		return
	# 收尾：回到原来那一侧、交叉一斩（对手往外飞）
	var home: Vector3 = f["home"]
	var want2 := tc + home * 2.6 - Vector3(0.0, 0.95, 0.0)
	_tele(tc, want2)
	var c2 := player.center()
	var dv2 := (tc - c2).normalized()
	player.air.rig.play("zs22_flx")
	ZsFx.m1_slash(c2 + dv2 * 1.3, dv2, 5, false)
	ZsFx.x_hit(tc, dv2, false, true)
	HeroFx.send(player, FX_FLURRY, tc, dv2, float(f["n"]))
	if _strike(t, R_FIN_U, {"kb": 14.0, "stun": 0.8, "pstun": 0.6, "heavy": true, "launch": "fwd", "dir": (dv2 + Vector3.UP * 0.25).normalized()}):
		f["u"] = float(f["u"]) + R_FIN_U
	stat["r_u"] = float(f["u"])
	stat["r_n"] = int(f["n"])
	Combat.hitstop(0.08)
	_cam(0.3, 6.0, 0.25)
	Sfx.play("cut_burst", -3.0, 0.95)
	_flurry = {}
	_after(0.3, func() -> void: _end_move("zs22_r"))


## 瞬移到 want（脚底坐标；先过 safe_spot），留一道残影、镜头平滑跟过去
func _tele(pivot: Vector3, want: Vector3, ghost := false) -> void:
	var to: Vector3 = player.air.safe_spot(pivot, want)
	if to == Vector3.INF:
		return
	var old := player.global_position
	if ghost:
		Vfx.body_ghost(player.visual, ZsFx.main(_look_aw()), 0.32, 0.2)      # 带骨骼的皮肤模型要现烘一份网格：贵，千斩里隔刀才留
	player.global_position = to
	player.velocity = Vector3.ZERO
	if player.cam != null and player.cam.has_method("warp_follow"):
		player.cam.call("warp_follow", old - to)
	var d := pivot - player.center()
	d.y = 0.0
	if d.length_squared() > 0.01:
		var yaw := atan2(-d.x, -d.z)
		player.face_now(yaw)
		player.air.face_yaw = yaw
		player.air.has_face = true


func _end_move(id: String) -> void:
	var air := player.air
	if air.state == air.A.ATTACK and air.move_id == id:
		air._to_idle()


# ---------- 终结 万雷归一 ----------

func _fin_go() -> void:
	var c := player.center()
	var t := _nearest_foe(c, F_RANGE)
	var center: Vector3
	if t != null:
		center = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		center = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * F_AHEAD
	var g := Vector3(center.x, maxf(floor_y(center), center.y - 1.4), center.z)
	var cl := ZsFx.cloud(g + Vector3.UP * F_CLOUD_H, F_CLOUD_R + 0.5, F_STORM + 0.5)
	_fin = {"wr": weakref(t) if t != null else null, "g": g, "t": 0.0, "n": 0, "cloud": weakref(cl) if cl != null else null,
		"marks": _marks, "side": Vector3(c.x - g.x, 0.0, c.z - g.z).normalized() if Vector2(c.x - g.x, c.z - g.z).length() > 0.3 else -player.air._fwd()}
	# 人化一道白雷往天上走、隐身
	ZsFx.sky_bolt(c, c + Vector3.UP * 14.0, true, 0.32)
	Vfx.body_ghost(player.visual, ZsFx.main(true), 0.7, 0.35)
	_hide(true)
	HeroFx.send(player, FX_FIN_STORM, g, Vector3.UP, F_STORM)
	Sfx.fin("zidian_shuangzhan", F_STORM)
	_cam(0.2, 0.0, 0.0)
	_st("fin_cast", 1)


func _hide(on: bool) -> void:
	if _hidden == on:
		return
	_hidden = on
	if player != null and is_instance_valid(player.visual):
		ghost_alpha(player.visual, 0.0 if on else 1.0)


func _fin_tick(cdt: float) -> void:
	var f: Dictionary = _fin
	f["t"] = float(f["t"]) + cdt
	player.air.drive_vel = Vector3.ZERO
	var t: Node3D = (f["wr"] as WeakRef).get_ref() as Node3D if f["wr"] != null else null
	var g: Vector3 = f["g"]
	# 乌云慢慢跟着目标（F_TRACK 米 / 秒）
	if t != null and is_instance_valid(t) and Proj.alive(t):
		var tc := Proj.aim_of(t)
		var want := Vector3(tc.x, maxf(floor_y(tc), tc.y - 1.4), tc.z)
		var dv := want - g
		g += dv.limit_length(F_TRACK * cdt)
		f["g"] = g
	var cw: Variant = f["cloud"]
	var cl: Node3D = (cw as WeakRef).get_ref() as Node3D if cw is WeakRef else null
	if cl != null and is_instance_valid(cl):
		cl.global_position = g + Vector3.UP * F_CLOUD_H
	# 十二道白雷（chip：只扣血不打断）
	var due := mini(int(float(f["t"]) / (F_STORM / float(F_BOLTS + 1))), F_BOLTS)
	while int(f["n"]) < due:
		f["n"] = int(f["n"]) + 1
		var hit := g + Vector3(randf_range(-1.0, 1.0), 0.6, randf_range(-1.0, 1.0)) * F_CLOUD_R * 0.6
		if t != null and is_instance_valid(t) and Proj.alive(t):
			var tc2 := Proj.aim_of(t)
			if Vector2(tc2.x - g.x, tc2.z - g.z).length() <= F_CLOUD_R + Proj.body_r(t):
				hit = tc2
		var ang := randf() * TAU
		var top := g + Vector3(cos(ang) * 3.0, F_CLOUD_H - 0.4, sin(ang) * 3.0)
		ZsFx.sky_bolt(top, hit, true, 0.15)
		HeroFx.send(player, FX_FIN_BOLT, hit, top - hit, 1000.0)
		for e: Node3D in _foes():
			if Proj.aim_of(e).distance_to(hit) <= 1.8 + Proj.body_r(e):
				var info := {"dmg": units(F_BOLT_U), "kb": 0.0, "stun": 0.0, "pstun": 0.0, "chip": true, "heavy": false, "launch": "",
					"dir": Vector3.DOWN, "contact": Proj.aim_of(e)}
				if _hit_one(e, info) >= 0:
					_st("fin_bolt_hits", 1)
		Sfx.play("thunder", -14.0, 1.2 + randf() * 0.4)
	if not bool(f.get("tele", false)) and float(f["t"]) >= F_STORM - 0.38:
		f["tele"] = true
		ZsFx.cloud_x(g + Vector3.UP * (F_CLOUD_H - 0.6), f["side"] as Vector3, F_R, 0.4)
		HeroFx.send(player, FX_FIN_STORM, g, f["side"] as Vector3, 0.38 + 5000.0)
		Sfx.play("blade_draw", -4.0, 0.7)
	if float(f["t"]) >= F_STORM:
		_fin_cross()


func _fin_cross() -> void:
	var f: Dictionary = _fin
	_fin = {}
	var g: Vector3 = f["g"]
	var side: Vector3 = f["side"]
	var marks := int(f["marks"])
	var p := g + Vector3.UP * 1.3
	var cam_fwd := -side
	_fin_cross_fx(p, g, cam_fwd, F_R, true)
	HeroFx.send(player, FX_FIN_CROSS, p, cam_fwd, F_R)
	var n := 0
	var tot := 0.0
	var u := F_U + F_PER * float(marks)
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() > F_R + Proj.body_r(e) or ep.y - g.y > 7.0 or ep.y < g.y - 2.0:
			continue
		var d := Vector3(ep.x - g.x, 0.0, ep.z - g.z)
		var dn := d.normalized() if d.length_squared() > 0.04 else cam_fwd
		if _strike(e, u, {"kb": 16.0, "stun": 1.1, "pstun": 0.75, "heavy": true, "brk": true, "launch": "up", "dir": (dn + Vector3.UP * 0.6).normalized()}):
			n += 1
			tot += u
	if g.y - floor_y(g) < 1.0:
		blast(g, 4.5, 1.3)
	_mark_set(0)
	_hide(false)
	var want := g + side * 3.4 + Vector3.UP * 0.6
	_tele(g + Vector3.UP, want)
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	ZsFx.manga(p, 0.18)
	stat["fin_hits"] = n
	stat["fin_u"] = tot
	stat["fin_marks"] = marks
	_st("fin_land", 1)
	finish_all()


static func _fin_cross_fx(p: Vector3, g: Vector3, fwd: Vector3, r: float, aw: bool) -> void:
	if not ZsFx.ok():
		return
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var right := f.cross(Vector3.UP).normalized()
	# 天上劈下来的交叉巨斩：两道大新月（立着、朝镜头那一侧鼓出）+ 一根从云里落下的雷柱
	ZsFx.slash(p + Vector3.UP * 0.5, -f, (right + Vector3.UP).normalized(), r, 160, aw, 0.4, 1)
	ZsFx.slash(p + Vector3.UP * 0.5, -f, (-right + Vector3.UP).normalized(), r, 160, aw, 0.4, 1)
	ZsFx.sky_bolt(g + Vector3.UP * F_CLOUD_H, g, aw, 0.45)
	ZsFx.x_hit(p, f, aw, true)
	ZsFx.scorch(g, f, r * 1.9, 2.4, aw)
	QiFx.wave(g + Vector3.UP * 0.3, r * 2.2, ZsFx.main(aw), 0.45, false, 0.06)
	QiFx.wave(g + Vector3.UP * 0.3, r * 1.4, ZsFx.main(aw), 0.32, false, 0.05, 0.08)
	CgFx.ring_warp(g + Vector3.UP * 0.2, Vector3.UP, r * 1.6, ZsFx.main(aw), 0.5, 0.07)
	CgFx.needles(g, Vector3.UP, 2, ZsFx.main(aw), false, r * 1.2, 0.4, 0.1, 20)
	Vfx.shockwave(g, Vector3.UP, Color.WHITE.lerp(ZsFx.main(aw), 0.4), 2.4)
	Vfx.dust(g, 16 if not Vfx.lite else 9, 6.0, 1.4)
	if not Vfx.lite:
		Vfx.space_crack(p, ZsFx.main(aw), 3.2, 5, 0.5, 0.4)
	Sfx.play("cut_burst", 0.0, 0.7)
	Sfx.play("thunder", -1.0, 0.7)
	Sfx.play("quake", -4.0, 0.8)


# ---------- 雷印 ----------

func _mark_set(n: int) -> void:
	n = clampi(n, 0, MARK_MAX)
	if n > _marks:
		_mark_t = MARK_DECAY
	if n == _marks:
		return
	_marks = n
	var b := _body()
	if b != null:
		b.call("set_marks", n)
	HeroFx.send(player, FX_MARKS, player.center(), Vector3.UP, float(n) + (1000.0 if _look_aw() else 0.0))
	stat["marks_max"] = maxi(int(stat.get("marks_max", 0)), n)


# ---------- 判定小工具 ----------

func _foes() -> Array:
	var out: Array = []
	if player == null or not player.is_inside_tree():
		return out
	for e: Node3D in Proj.targets(player.get_tree()):
		if Proj.alive(e):
			out.append(e)
	return out


func _foes_in(c: Vector3, r: float) -> Array:
	var out: Array = []
	for e: Node3D in _foes():
		if Proj.aim_of(e).distance_to(c) <= r + Proj.body_r(e):
			out.append(e)
	return out


func _nearest_foe(c: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for e: Node3D in _foes():
		var d := Proj.aim_of(e).distance_to(c) - Proj.body_r(e)
		if d <= bd:
			bd = d
			best = e
	return best


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return p.distance_to(a)
	var u := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * u)


## 打一下：伤害按单位（熟练倍率 _hit_one 里乘）；返回打中没有
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": str(opt.get("launch", "")), "dir": d}
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0


# ---------- 每帧 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)
	_flash_t = maxf(_flash_t - dt, 0.0)
	if _aura_t > 0.0:
		_aura_t = maxf(_aura_t - cdt, 0.0)
		Sfx.loop("zs_aura", "elem_bolt_loop", -11.0)
		if _aura_t <= 0.0:
			_aura_aw = false
			var b := _body()
			if b != null:
				b.call("aura", false)
	if _marks > 0:
		_mark_t -= cdt
		if _mark_t <= 0.0:
			_mark_t = MARK_DECAY
			_mark_set(_marks - 1)
	_beat_clock(dt)
	# 节拍点：刀身一闪 + 叮（不管打没打中，练手感）
	var air := player.air
	if _fruit_on() and air.state == air.A.ATTACK and _is_m1(air.move_id) and _ding_id != air.move_id:
		var bt := _beat_at(air.move_id)
		if bt > 0.0 and float(air._t) >= bt - 0.01:
			_ding_id = air.move_id
			var b2 := _body()
			if b2 != null:
				b2.call("flash", 0.7)
			Sfx.play("block", -13.0, 2.1)
	if not _dash.is_empty():
		_dash_tick(cdt)
	if not _xws.is_empty():
		_xw_tick(cdt)
	if not _fields.is_empty():
		_field_tick(cdt)
	if not _flurry.is_empty():
		_flurry_tick(cdt)
	if not _fin.is_empty():
		_fin_tick(cdt)
	# 延时的判定 / 画面
	if not _evs.is_empty():
		var due: Array = []
		for k in range(_evs.size() - 1, -1, -1):
			var ev: Array = _evs[k]
			ev[0] = float(ev[0]) - cdt
			if float(ev[0]) <= 0.0:
				_evs.remove_at(k)
				due.append(ev)
		due.reverse()
		for ev: Array in due:
			if int(ev[1]) == _gen and _fruit_on():
				(ev[2] as Callable).call()


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func _reset_state() -> void:
	_evs.clear()
	_xws.clear()
	_fields.clear()
	_dash = {}
	_dash_plan = {}
	_flurry = {}
	_fin = {}
	_aura_t = 0.0
	_aura_aw = false
	_perf_next = false
	_streak = 0
	_press_id = ""
	_flash_t = 0.0


func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	_marks = 0
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())
	if _beat == null or not is_instance_valid(_beat):
		_beat = ZsBeat.new()
		_beat.set("kit", self)
		add_child(_beat)


func on_fruit_end() -> void:
	_hide(false)
	_reset_state()
	_marks = 0
	if _beat != null and is_instance_valid(_beat):
		_beat.queue_free()
	_beat = null
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


static func _end_fx(c: Vector3) -> void:
	if ZsFx.ok():
		QiFx.wave(c, 2.6, ZsFx.main(false), 0.25, false, 0.03)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _body() -> Node3D:
	return ZsBlades.of(player.hero) if player != null and player.hero != null else null


func _cam(trauma: float, fov: float, impact: float) -> void:
	var cam: Node = player.cam
	if cam == null:
		return
	if trauma > 0.0 and cam.has_method("add_trauma"):
		cam.call("add_trauma", trauma)
	if fov > 0.0 and cam.has_method("fov_punch"):
		cam.call("fov_punch", fov)
	if impact > 0.0 and cam.has_method("impact"):
		cam.call("impact", impact)


func _st(k: String, add: int) -> void:
	stat[k] = int(stat.get(k, 0)) + add


# ---------- 联机画面（别人机器上）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			var hs: Array = [pos + Vector3(0.4, -0.2, 0.0), pos + Vector3(-0.4, -0.2, 0.0)]
			var bd := ZsBlades.near(pos, 2.5)
			if bd != null:
				hs = [bd.call("base_pos", 0), bd.call("base_pos", 1)]
			_eat_fx(pos, hs, aw)
		FX_END:
			_end_fx(pos)
		FX_SLASH:
			var iv := int(round(v))
			var step := iv % 10
			var perf := (iv / 100) % 10 == 1
			var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
			ZsFx.m1_slash(pos, f, clampi(step, 0, 5), aw)
			if perf:
				Vfx.line_sparks(pos + f, Vector3.UP, ZsFx.SAKURA, 6, 6.0, 140.0, 0.3)
		FX_PERFECT:
			ZsFx.perfect_burst(pos, aw)
		FX_MARKS:
			var b2 := ZsBlades.near(pos, 3.0)
			if b2 != null:
				b2.call("set_marks", int(round(v)))
		FX_STEP:
			ZsFx.step_trail(pos, pos + dir, aw)
		FX_RLINE:
			ZsFx.rline(pos, pos + dir, aw, LINE_T)
		FX_STEP_BURST:
			ZsFx.rline_burst(pos, pos + dir, aw)
		FX_CROSS:
			ZsFx.x_wave(pos, dir, v, Z_SPEED, aw, Z_R)
			Sfx.play("cut_burst", -9.0, 1.1)
		FX_AURA:
			_aura_fx(pos, aw)
		FX_ARC:
			ZsFx.bolt(pos, pos + dir, aw, 0.1, 0.22)
		FX_FLURRY_WARN:
			ZsFx.warn_ring(pos, v, 0.4, false)
		FX_FLURRY_CUT:
			ZsFx.bolt(pos, pos + dir, aw, 0.08, 0.16, 4)
			var tgt := pos + dir + dir.normalized() * R_RING
			ZsFx.cut_hit(tgt, dir.normalized().cross(Vector3.UP), dir.normalized(), aw, false)
		FX_FLURRY:
			ZsFx.x_hit(pos, dir, false, true)
		FX_AWK:
			_awk_fx(pos + Vector3.UP, pos, v)
		FX_FIN_STORM:
			if roll >= 5000.0:
				ZsFx.cloud_x(pos + Vector3.UP * (F_CLOUD_H - 0.6), dir, F_R, 0.4)
			else:
				ZsFx.cloud(pos + Vector3.UP * F_CLOUD_H, F_CLOUD_R + 0.5, F_STORM + 0.5)
				Sfx.play("thunder", -6.0, 0.85)
		FX_FIN_BOLT:
			ZsFx.sky_bolt(pos + dir, pos, true, 0.15)
		FX_FIN_CROSS:
			var g := pos - Vector3.UP * 1.3
			_fin_cross_fx(pos, g, dir, v, true)
		FX_FIELD:
			ZsFx.cross_field(pos, dir, v, AZ_T, true)
		FX_FIELD_TICK:
			ZsFx.field_tick(pos, dir, v, true)
		FX_FLASH:
			ZsFx.step_trail(pos, pos + dir, aw)
		FX_Z_AIM:
			ZsFx.aim_line(pos, dir, v, aw, 0.25)


## 远端：离 pos 最近的人（本机主角 / 联机木偶 / 野怪 / 木桩），within 米内
static func _node_near(pos: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var tree := Vfx.root.get_tree()
	var cands: Array = []
	cands.append_array(tree.get_nodes_in_group("player"))
	cands.append_array(Proj.targets(tree))
	var best: Node3D = null
	var bd := within
	for n: Variant in cands:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var nd := n as Node3D
		var p := nd.global_position + Vector3.UP * 1.0
		if nd is EnemyDummy:
			p = (nd as EnemyDummy).aim_point()
		elif nd.has_method("center"):
			p = nd.call("center")
		var d := p.distance_to(pos)
		if d < bd:
			bd = d
			best = nd
	return best


## 预热：刀 / 雷印 / 锯齿环 / 乌云 + 紫电三色刀光（hero_fx.warm 按号段自动调）
static func warm_nodes() -> Array:
	return ZsFx.warm_nodes()
