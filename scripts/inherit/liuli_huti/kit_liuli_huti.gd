extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「琉璃护体」的技能脚本（2026-12-02，灵阶 · 护；设计 _tasks/inherit/liuli_huti/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 LiuliHutiKit），air_melee._layer_moves = def_liuli_huti.DEF.moves。
##
## 换 M1（framework.md 第十二节）：m1_chain() = 晶盾三击 lh17_m1a / m1b / m1c（觉醒 am1*），走拳脚判定（盾扫 aoe、盾砸霸体打飞）。
## 受击钩子 hurt_hook（只在传承中）：
##   1. 镜子挡箭：远程（info.ranged）从攻击方（src 的瞄准点；没有就按 −dir 反推 20 米）到我这条线穿过我的镜子 → {"res": 1}，镜面彩光波纹 + FX_PANE_HIT
##   2. 盾击挡格帧：M1 起手到判定之间（air._t < hit）、正面（面朝和来向夹角 < 70°）：远程 = 挡下（res 1，FX_BLOCK）；近战 = 伤害 ×0.5
##   3. 金身：破防一下 = 提前碎（只炸一半）、这一下照常；否则伤害 ×0.4（不坏 ×0.25）、不吃击退
## 琉璃镜（lh_pane.gd）：本机建、FX_PANE 让对面也建一面一样的（只画）。镜心在「人胸口的高度」（人低于 1.8 米就立在地上）—— 空战里浮着打也挡得到。
##   E 琉璃镜   按住 = 布镜（3C）：虚影镜跟着准星落点（12 米内）、拖动 / 左右转角度（±75°）、折射预览线；松手立镜（点一下 = 身前 4 米、朝瞄准方向）。
##              落下 2.2 米内 0.4、推开；镜子 6 秒、最多 2 面（觉醒 4 面，顶掉最老的）
##   Z 棱光弹   盾心射出，40 米/秒 30 米：0.55（远程，护体能拨）；穿过自己的镜子（含镜牢）→ 一分三（±20°，每道 0.3 穿透，一人最多 2 道）
##   Q 琉璃金身 2.5 秒（觉醒 4 秒）：−60%（−75%）、不吃击退、移动 ×0.4；到时 / 再按 Q 碎开 4.5 米 0.6（1.0 + 晶刺 2 秒）；破防敲碎只炸一半
##   R 万象琉璃 16 米内目标四周 6 面镜（半径 6，0.6 秒内一面面长出来，缝 ≈ 2 米）→ 光从盾心进去，在镜子间折 6 次（每折一条穿过圈心的直径，0.1 秒一折，每折 0.18）
##   觉醒：双镜（±30° 两面、各 0.5）· 七彩棱光（分七道 0.22、一人最多 4 道，分出来的再碰镜分三道 0.15）· 不坏 · 万华镜狱（终结：12 面镜穹、光折 12 次各 0.1 → 塌 0.9，放完 finish_all）
## 延时的判定都走 _after（认 _gen；战斗时钟）。号段 1510~1539（inherit_defs.fx_range）。故意不写 class_name。

const Def := preload("res://scripts/inherit/liuli_huti/def_liuli_huti.gd")
const Look := preload("res://scripts/inherit/liuli_huti/look_liuli_huti.gd")
const LhFx := preload("res://scripts/inherit/liuli_huti/lh_fx.gd")
const LhPane := preload("res://scripts/inherit/liuli_huti/lh_pane.gd")
const LhShield := preload("res://scripts/inherit/liuli_huti/lh_shield.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1510
const FX_EAT := FX0 + 0          # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1          # 传承结束：pos 人
const FX_PANE := FX0 + 2         # 立镜：pos 镜底中心 / dir 法线 / roll 存在秒（≤9）+ 10 × 编号（<90）+ 1000 × 觉醒 + 2000 × 镜牢 + 4000 × 镜穹上圈（往里倾）
const FX_PANE_END := FX0 + 3     # 镜碎：pos 镜心 / roll 编号
const FX_PANE_HIT := FX0 + 4     # 镜子挡下一箭：pos 挡下的点 / dir 来向
const FX_BOLT := FX0 + 5         # 棱光弹：pos 出手点 / dir 方向 / roll 飞多远 + 1000 × 觉醒
const FX_SPLIT := FX0 + 6        # 穿镜分光：pos 穿镜点 / dir 中间那道 / roll 道数 + 10 × 扇角（度）+ 1000 × 觉醒
const FX_SHELL := FX0 + 7        # 金身开：pos 人 / roll 秒 + 1000 × 觉醒
const FX_SHATTER := FX0 + 8      # 金身碎：pos 人 / roll 半径 + 1000 × 觉醒
const FX_CAGE := FX0 + 9         # 镜牢：pos 圈心 / roll 半径 + 1000 × 觉醒
const FX_BEAM := FX0 + 10        # 光束一折：pos 起点 / dir 终点 − 起点 / roll 第几折 + 1000 × 觉醒
const FX_BLOCK := FX0 + 11       # 盾击挡格帧挡下：pos 盾面 / dir 来向
const FX_AWK := FX0 + 12         # 觉醒开场：pos 人（地面）/ roll 半径
const FX_FIN_DOME := FX0 + 13    # 终结镜穹合拢：pos 穹心 / roll 半径
const FX_FIN_CRUSH := FX0 + 14   # 终结镜穹塌：pos 穹心 / roll 半径
const FX_M1 := FX0 + 15          # 盾击一下：pos 盾前 / dir 朝向 / roll 段 + 1000 × 觉醒
const FX_SPIKES := FX0 + 16      # 一圈晶刺：pos 地面 / roll 半径 + 100 × 停几秒（整数）+ 1000 × 觉醒
const FX_CAGE_WARN := FX0 + 17   # 镜牢 / 镜穹按下那一刻：落点预告（地上往里收的一圈）：pos 圈心（地面）/ roll 半径 + 1000 × 觉醒

## 每招 [平时, 觉醒] 的招式 id
const MV := [["lh17_e", "lh17_ae"], ["lh17_z", "lh17_az"], ["lh17_q", "lh17_aq"], ["lh17_r", "lh17_ar"]]
const M1 := ["lh17_m1a", "lh17_m1b", "lh17_m1c"]
const M1_AW := ["lh17_am1a", "lh17_am1b", "lh17_am1c"]

# ---- 琉璃镜 ----
const PANE_LIFE := 6.0
const PANE_MAX := 2
const PANE_MAX_AW := 4
const PANE_H := 3.5
const E_U := 0.4
const AE_U := 0.5
const E_R := 2.2
const E_KB := 6.0
const AIM_MAX := 2.0
const AIM_TAP := 0.15
const AIM_NEAR := 2.5
const AIM_FAR := 12.0
const AIM_TAP_D := 4.0
const AIM_YAW_MAX := 1.31      # 75°
const AE_SPREAD := 0.52        # 双镜 ±30°
# ---- 棱光弹 ----
const Z_U := 0.55
const Z_SPEED := 40.0
const Z_RANGE := 30.0
const Z_R := 0.6
const SPLIT_U := 0.3
const SPLIT_N := 3
const SPLIT_FAN := 0.349       # ±20°
const SPLIT_RANGE := 14.0
const SPLIT_CAP := 2
const AZ_U := 0.22
const AZ_N := 7
const AZ_FAN := 0.785          # ±45°
const AZ_CAP := 4
const AZ2_U := 0.15
# ---- 金身 ----
const Q_DUR := 2.5
const AQ_DUR := 4.0
const Q_TAKE := 0.4
const AQ_TAKE := 0.25
const Q_MOVE := 0.4
const Q_R := 4.5
const Q_U := 0.6
const AQ_U := 1.0
const Q_WARN := 0.3
const AQ_SPIKE_T := 2.0
const AQ_SPIKE_U := 0.1
# ---- 镜牢 ----
const R_RANGE := 16.0
const R_RING := 6.0
const R_GROW := 0.6
const R_LIFE := 4.0
const R_U := 0.18
const R_GAP := 0.1
const R_W := 1.3
const R_AHEAD := 8.0
# ---- 终结 镜穹 ----
const F_RANGE := 20.0
const F_RING := 7.0
const F_TOP_R := 3.6
const F_TOP_H := 3.4
const F_TILT := 0.87
const F_BEAMS := 12
const F_BEAM_U := 0.1
const F_GAP := 0.1
const F_U := 0.9
const F_CRUSH_R := 7.5
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var _pid := 0
var _aim: Dictionary = {}
var _place_q: Array = []         # 立镜（E 的招式判定那一下立）：[[base, normal], …]
var _bolts: Array = []           # 棱光弹（判定）
var _zcap: Dictionary = {}       # 这一发分光：每人吃了几道
var _shell_t := 0.0
var _shell_aw := false
var _shell_warned := false
var _spikes: Dictionary = {}     # 不坏碎开后的晶刺圈：{g, r, t, n}
var _cage: Dictionary = {}
var _fin: Dictionary = {}
var _evs: Array = []
var _r_lock := Vector3.INF        # 镜牢 / 镜穹的圈心：按下那一刻锁定（联机里对面的木偶落后，判定那一下再找人会把闪开的人也圈回来）


# ---------- 换 M1 ----------

func m1_chain() -> Array:
	if not _fruit_on():
		return []
	return M1_AW if _look_aw() else M1


func _is_m1(id: String) -> bool:
	return M1.has(id) or M1_AW.has(id)


func btn_text(id: String) -> String:
	return "盾" if id == "attack" and _fruit_on() else ""


# ---------- 受击钩子 ----------

func hurt_hook(src: Node3D, info: Dictionary) -> Dictionary:
	if not _fruit_on():
		return {}
	var ranged := bool(info.get("ranged", false))
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var c := player.center()
	# 1. 镜子挡箭
	if ranged:
		var from := c - (dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD) * 20.0
		if src != null and is_instance_valid(src) and Proj.alive(src):
			from = Proj.aim_of(src)
		for pn: Node3D in _my_panes():
			var x: Vector3 = pn.call("seg_hit", from, c, 0.1)
			if x != Vector3.INF:
				pn.call("ripple", x)
				HeroFx.send(player, FX_PANE_HIT, x, dir, 0.0)
				Sfx.play("block", -4.0, 1.6)
				_st("pane_blocks", 1)
				return {"res": 1}
	# 2. 盾击挡格帧
	var air := player.air
	if air.state == air.A.ATTACK and _is_m1(air.move_id) and float(air._t) < float(air._mv(air.move_id)["hit"]):
		var f: Vector3 = air._fwd()
		var df := Vector3(dir.x, 0.0, dir.z)
		if df.length_squared() > 1e-4 and f.dot(-df.normalized()) > 0.34:
			var b := _body()
			var sp: Vector3 = b.call("core_pos") if b != null else c + f
			if ranged:
				LhFx.ripple(sp, -df.normalized(), _look_aw(), true)
				HeroFx.send(player, FX_BLOCK, sp, dir, 0.0)
				if b != null:
					b.call("flash", 1.4)
				Sfx.play("block", -2.0, 1.4)
				_st("m1_blocks", 1)
				return {"res": 1}
			var i1 := info.duplicate()
			i1["dmg"] = float(info.get("dmg", 0.0)) * 0.5
			LhFx.ripple(sp, -df.normalized(), _look_aw())
			_st("m1_halved", 1)
			return {"info": i1}
	# 3. 金身
	if _shell_t > 0.0:
		if bool(info.get("brk", false)):
			_st("shell_broken", 1)
			_shatter(true)
			return {}
		var i2 := info.duplicate()
		i2["dmg"] = float(info.get("dmg", 0.0)) * (AQ_TAKE if _shell_aw else Q_TAKE)
		i2["kb"] = 0.0
		i2["launch"] = ""
		var b2 := _body()
		if b2 != null:
			b2.call("flash", 0.6)
		_st("shell_took", 1)
		return {"info": i2}
	return {}


# ---------- 出招 ----------

func press(i: int) -> void:
	# 金身里再按 Q = 提前碎开（不走冷却）
	if i == 2 and _shell_t > 0.0 and _fruit_on():
		_shatter(false)
		return
	super.press(i)


func release(i: int) -> void:
	if i == 0 and not _aim.is_empty():
		_place()


func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _cage.is_empty() or not _fin.is_empty():
		return false
	var air := player.air
	if i == 0:
		if not _aim.is_empty():
			return false
		_aim_begin(aw)
		return true
	var id := str(MV[i][1 if aw else 0])
	if i == 3:
		var t := air.pick_target()
		var rng := F_RANGE if aw else R_RANGE
		if t == null or Proj.aim_of(t).distance_to(player.center()) - Proj.body_r(t) > rng:
			var nt := _nearest_foe(player.center(), rng)
			t = nt if nt != null else t
		return air.kit_move(id, t, false, t == null)
	return air.kit_move(id, air.pick_target(), false, true)


func move_k() -> float:
	if _shell_t > 0.0:
		return Q_MOVE
	if not _aim.is_empty():
		return 0.6
	return 1.0


func net_bits() -> int:
	return FORM_FLAG if _shell_t > 0.0 else 0


func steer_input(i: int, x: float) -> void:
	if i == 0 and not _aim.is_empty():
		_aim["yaw"] = clampf(x, -1.0, 1.0) * AIM_YAW_MAX
		_aim["steer"] = true


## 3C 软镜头：布镜时往下歪一点、拉远、广一点（看得见几何）；举盾（护体）收近一点
func cam_req() -> Dictionary:
	if not _aim.is_empty():
		return {"pitch": -0.18, "dist": 1.15, "fov": 4.0, "rate": 5.0}
	if not _fin.is_empty() or not _cage.is_empty():
		return {"dist": 1.25, "height": 0.8, "rate": 3.0}
	var air := player.air
	if air.state == air.A.GUARD:
		return {"dist": 0.9, "rate": 5.0}
	return {}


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
			_e_hit(id == "lh17_ae")
		"z":
			_z(id == "lh17_az")
		"q":
			_q(id == "lh17_aq")
		"r":
			if id == "lh17_ar":
				_fin_go()
			else:
				_r()


func _on_start(tag: String, _id: String, aw: bool) -> void:
	var b := _body()
	if b != null:
		b.call("raise", 1.0)
		b.call("flash", 0.8)
	var c := player.center()
	match tag:
		"z":
			if b != null:
				Vfx.glint(b.call("core_pos"), Color.WHITE, 1.2)
			QiFx.wave(c, 2.6, LhFx.main(aw), 0.2, true, 0.04)
			Sfx.play("ice_form", -10.0, 1.5)
		"q":
			QiFx.wave(c, 3.0, LhFx.main(aw), 0.2, true, 0.05)
			Sfx.play("ice_form", -6.0, 1.0)
		"r":
			QiFx.wave(c, 4.0, LhFx.main(aw), 0.3, true, 0.05)
			_r_lock = _r_center(F_RANGE if aw else R_RANGE)
			var gl := Vector3(_r_lock.x, floor_y(_r_lock), _r_lock.z)
			var rr := F_RING if aw else R_RING
			_cage_warn_fx(gl, rr, aw)
			HeroFx.send(player, FX_CAGE_WARN, gl, Vector3.UP, rr + (1000.0 if aw else 0.0))
			Sfx.play("ice_form", -4.0, 0.8)


# ---------- M1 晶盾三击 ----------

func _m1_start(id: String, aw: bool) -> void:
	var b := _body()
	if b != null:
		b.call("raise", 1.0)
		b.call("flash", 0.5)
	var step := maxi(M1.find(id), M1_AW.find(id))
	if step == 2:
		QiFx.wave(player.center(), 2.4, LhFx.main(aw), 0.18, true, 0.04)


func _m1_hit(id: String, aw: bool, data: Dictionary) -> void:
	var step := maxi(M1.find(id), M1_AW.find(id))
	var f: Vector3 = player.air._fwd()
	var c := player.center() + f * 1.1
	_m1_fx(c, f, step, aw, player.global_position)
	HeroFx.send(player, FX_M1, c, f, float(step) + (1000.0 if aw else 0.0))
	if bool(data.get("hit", false)):
		var pos: Vector3 = data.get("pos", c)
		LhFx.ripple(pos, -f, aw, step == 2)
		_st("m1_hits", 1)
	if aw and step == 2:
		var g := Vector3(c.x, floor_y(c), c.z)
		if c.y - g.y < 3.0:
			LhFx.spike_ring(g, 1.8, 7, 0.6, true)


## 盾击的画面：盾推 = 身前一圈立着的晶光（ring_warp）+ 冲击环；盾扫 = 一道立在镜头前的彩边月弧；盾砸 = 往下的大弧 + 地上浅坑 + 一圈晶刺
static func _m1_fx(c: Vector3, f: Vector3, step: int, aw: bool, feet: Vector3) -> void:
	if not LhFx.ok():
		return
	var right := f.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var up := right.cross(f).normalized()
	var pal := [Color.WHITE, LhFx.main(aw), Color(0.06, 0.12, 0.3) if not aw else Color(0.03, 0.02, 0.08)]
	match step:
		0:
			CgFx.ring_warp(c, f, 1.3, LhFx.main(aw), 0.3, 0.05)
			Vfx.shockwave(c, f, Color.WHITE.lerp(LhFx.main(aw), 0.5), 0.8)
			for i in 4:
				Vfx.glint(c + right * randf_range(-0.6, 0.6) + up * randf_range(-0.5, 0.5), LhFx.prism(aw, i), 0.55)
		1:
			_arc(c - (up * 0.9 - right * 0.35 + f * 0.4).normalized() * 1.6, (up * 0.9 - right * 0.35 + f * 0.45).normalized(), (-right * 0.94 - up * 0.2).normalized(), 2.1, pal, 0.22)
			for i in 4:
				Vfx.glint(c - right * (1.2 - 0.8 * float(i)) + up * 0.3, LhFx.prism(aw, i), 0.5)
		_:
			_arc(c + up * 0.4 - (f * 0.6 + up * 0.2).normalized() * 1.0, (f * 0.6 + up * 0.5).normalized(), -up, 2.4, pal, 0.26)
			Vfx.shockwave(c - up * 0.5, Vector3.UP, Color.WHITE.lerp(LhFx.main(aw), 0.4), 1.2)
			QiFx.wave(Vector3(c.x, feet.y + 0.1, c.z), 3.2, LhFx.main(aw), 0.3, false, 0.045)
	Sfx.play("ice_shatter" if step == 2 else "punch_heavy", -6.0 if step == 2 else -4.0, 1.2 + 0.1 * float(step))


## 一弯月弧（苍鸿的新月网格 + 琉璃三色：白刃 / 浅青 / 深蓝底）
static func _arc(center: Vector3, bulge: Vector3, swing: Vector3, r: float, pal: Array, dur: float) -> void:
	var b := CgFx.arc_basis(bulge, swing)
	var m := CgFx.wave_mat(pal, 0.8, 4.0)
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx.crescent(150, 0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.add_to_group(LhFx.GROUP)
	mi.global_transform = Transform3D(b.rotated(b.y, 0.5).scaled(Vector3.ONE * r * 0.84), center)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(b.y, -0.16).scaled(Vector3.ONE * r * 1.1), center), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var b := _body()
	var p: Vector3 = b.call("core_pos") if b != null else player.center()
	_eat_fx(player.center(), p, aw)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(c: Vector3, shield_p: Vector3, aw: bool) -> void:
	if not LhFx.ok():
		return
	LhFx.ripple(shield_p, Vector3.UP, aw, true)
	QiFx.wave(c, 4.0, LhFx.main(aw), 0.32, false, 0.04)
	CgFx.needles(c, Vector3.UP, 1, LhFx.main(aw), false, 2.4, 0.3, 0.07, 16)
	Sfx.play("ice_form", -4.0, 1.1)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("flash", 1.2)
		b.call("raise", 1.0)
	_eat_fx(player.center(), b.call("core_pos") if b != null else player.center(), _look_aw())


func _awk_hit() -> void:
	var c := player.center()
	var g := Vector3(c.x, maxf(floor_y(c), c.y - 3.0), c.z)
	_awk_fx(g, AWK_R)
	HeroFx.send(player, FX_AWK, g, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": (d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD) + Vector3.UP * 0.3})
	_mini_sync()
	_cam(0.22, 5.0, 0.0)


static func _awk_fx(g: Vector3, r: float) -> void:
	if not LhFx.ok():
		return
	LhFx.spike_ring(g, r * 0.7, 14 if not Vfx.lite else 9, 0.7, true)
	LhFx.spike_ring(g, r * 0.4, 8 if not Vfx.lite else 5, 0.6, true)
	QiFx.wave(g + Vector3.UP * 0.3, r, LhFx.main(true), 0.36, false, 0.05)
	CgFx.ring_warp(g + Vector3.UP * 0.2, Vector3.UP, r * 0.85, LhFx.main(true), 0.4, 0.06)
	Vfx.shockwave(g + Vector3.UP * 0.2, Vector3.UP, Color.WHITE.lerp(LhFx.main(true), 0.4), 1.8)
	Sfx.play("ice_shatter", -2.0, 0.8)


# ---------- E 琉璃镜：布镜（3C）----------

func _aim_begin(aw: bool) -> void:
	var gh: Array = []
	for k in (2 if aw else 1):
		var g := LhPane.spawn(player.global_position, Vector3.FORWARD, 99.0, aw, 0, "ghost", false, true)
		if g != null:
			gh.append(g)
	var lm := MeshInstance3D.new()
	lm.mesh = ImmediateMesh.new()
	lm.material_override = LhFx.line_mat()
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if Vfx.root != null:
		Vfx.root.add_child(lm)
	_aim = {"t": 0.0, "aw": aw, "yaw": 0.0, "steer": false, "ghosts": gh, "line": lm, "spots": []}
	var b := _body()
	if b != null:
		b.call("raise", 1.0)
	_aim_update(0.0)
	_st("aim_begin", 1)


## 落点：镜头中心的射线落到地上（12 米内、至少 2.5 米）；没落到地上就身前 6 米。镜面朝「我 → 落点」的方向，再按拖动转 ±75°
func _aim_spots() -> Array:
	var c := player.center()
	var gy := floor_y(c)
	var fwd: Vector3 = player.cam.call("flat_forward") if player.cam != null and player.cam.has_method("flat_forward") else player.air._fwd()
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 1e-4 else Vector3.FORWARD
	var rel := fwd * 6.0
	var cam3d := player.get_viewport().get_camera_3d()
	if cam3d != null:
		var o := cam3d.global_position
		var d := -cam3d.global_basis.z
		if d.y < -0.05:
			var t := (gy - o.y) / d.y
			var p := o + d * t
			rel = Vector3(p.x - c.x, 0.0, p.z - c.z)
	var l := rel.length()
	if l < AIM_NEAR:
		rel = (rel / l if l > 0.1 else fwd) * AIM_NEAR
	elif l > AIM_FAR:
		rel = rel / l * AIM_FAR
	if float(_aim.get("t", 0.0)) < AIM_TAP and not bool(_aim.get("steer", false)):
		var ad := aim_dir(player.air.target)
		ad.y = 0.0
		rel = (ad.normalized() if ad.length_squared() > 1e-4 else fwd) * AIM_TAP_D
	var n0 := rel.normalized().rotated(Vector3.UP, float(_aim.get("yaw", 0.0)))
	var aw := bool(_aim.get("aw", false))
	var out: Array = []
	var offs: Array = [0.0] if not aw else [AE_SPREAD, -AE_SPREAD]
	for a: float in offs:
		var r2 := rel.rotated(Vector3.UP, a * 0.5) * (1.0 if not aw else 1.08)
		var p2 := c + r2
		var by := maxf(floor_y(p2), c.y - PANE_H * 0.5)
		out.append([Vector3(p2.x, by, p2.z), n0.rotated(Vector3.UP, a)])
	return out


func _aim_update(dt: float) -> void:
	_aim["t"] = float(_aim["t"]) + dt
	# 键盘按住 E 时左右转（触屏走 steer_input 拖动）
	var sx := stick().x
	if absf(sx) > 0.3 and not bool(_aim.get("steer", false)):
		_aim["yaw"] = clampf(float(_aim["yaw"]) + sx * 2.2 * dt, -AIM_YAW_MAX, AIM_YAW_MAX)
	var spots := _aim_spots()
	_aim["spots"] = spots
	var gh: Array = _aim["ghosts"]
	for k in gh.size():
		var g := gh[k] as Node3D
		if is_instance_valid(g) and k < spots.size():
			g.call("place", (spots[k] as Array)[0], (spots[k] as Array)[1])
	# 折射预览线：盾心 → 镜心，镜心再分三道（觉醒七道）往外 10 米
	var lm := _aim["line"] as MeshInstance3D
	if is_instance_valid(lm):
		var im := lm.mesh as ImmediateMesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var b := _body()
		var sp: Vector3 = b.call("core_pos") if b != null else player.center()
		var aw := bool(_aim["aw"])
		var ph := float(_aim["t"]) * 2.0
		for s2: Array in spots:
			var pc: Vector3 = (s2[0] as Vector3) + Vector3.UP * PANE_H * 0.5
			LhFx.dash_strip(im, sp, pc, 0.2, aw, 0.6, 0.95, ph)
			var inc := pc - sp
			inc.y = 0.0
			inc = inc.normalized() if inc.length_squared() > 1e-4 else Vector3.FORWARD
			var n := AZ_N if aw else SPLIT_N
			var fan := AZ_FAN if aw else SPLIT_FAN
			for j in n:
				var a := lerpf(-fan, fan, float(j) / float(maxi(n - 1, 1)))
				LhFx.dash_strip(im, pc, pc + inc.rotated(Vector3.UP, a) * 10.0, 0.16, aw, 0.5, 0.9, ph)
		im.surface_end()
	if float(_aim["t"]) >= AIM_MAX:
		_place()


func _aim_clear() -> void:
	if _aim.is_empty():
		return
	for g: Variant in _aim["ghosts"]:
		if is_instance_valid(g):
			(g as Node).queue_free()
	var lm: Variant = _aim["line"]
	if is_instance_valid(lm):
		(lm as Node).queue_free()
	_aim = {}


## 松手 / 到时：锁定落点，出立镜那一招（判定那一下真的立）
func _place() -> void:
	if _aim.is_empty():
		return
	var aw := bool(_aim["aw"])
	var spots: Array = _aim_spots()
	stat["aim_t"] = float(_aim["t"])
	stat["aim_yaw"] = float(_aim["yaw"])
	_aim_clear()
	_place_q = spots
	if not player.air.kit_move("lh17_ae" if aw else "lh17_e", player.air.pick_target(), false, true):
		_e_hit(aw)      # 出不了招（挨打中）：镜子照立，不摆姿势


func _e_hit(aw: bool) -> void:
	var spots := _place_q
	_place_q = []
	if spots.is_empty():
		_aim = {"t": 0.0, "aw": aw, "yaw": 0.0, "steer": false}
		spots = _aim_spots()
		_aim = {}
	for s2: Array in spots:
		_pane_new(s2[0] as Vector3, s2[1] as Vector3, PANE_LIFE, aw, false)
		var pc: Vector3 = (s2[0] as Vector3) + Vector3.UP * PANE_H * 0.5
		var n := 0
		for e: Node3D in _foes_in(pc, E_R):
			var d := Proj.aim_of(e) - pc
			d.y = 0.0
			if _strike(e, AE_U if aw else E_U, {"kb": E_KB, "stun": 0.4, "pstun": 0.3, "dir": (d.normalized() if d.length_squared() > 0.01 else (s2[1] as Vector3)) + Vector3.UP * 0.2}):
				n += 1
		_st("e_hits", n)
		LhFx.shatter(pc - Vector3.UP * PANE_H * 0.45, 1.2, aw, s2[0] as Vector3)
	_cam(0.12, 3.0, 0.0)
	Sfx.play("inh_liuli_huti_sig", 0.0)
	_st("e_cast", 1)


## 立一面镜（本机 + 发给对面）；超过上限顶掉最老的
func _pane_new(base: Vector3, n: Vector3, life: float, aw: bool, cage: bool, tilt := 0.0) -> Node3D:
	_pid += 1
	var key := _key()
	if not cage:
		var mine: Array = []
		for pn: Node3D in _my_panes():
			if not bool(pn.get("cage")):
				mine.append(pn)
		var cap := PANE_MAX_AW if _look_aw() else PANE_MAX
		while mine.size() >= cap:
			var old: Node3D = mine.pop_front()
			_pane_end(old)
	var pn2 := LhPane.spawn(base, n, life, aw, _pid, key, cage, false, tilt)
	var roll := minf(life, 9.0) + 10.0 * float(_pid % 90) + (1000.0 if aw else 0.0) + (2000.0 if cage else 0.0) + (4000.0 if tilt > 0.01 else 0.0)
	HeroFx.send(player, FX_PANE, base, n, roll)
	_mini_sync()
	_st("panes", 1)
	return pn2


func _pane_end(pn: Node3D) -> void:
	if pn == null or not is_instance_valid(pn):
		return
	HeroFx.send(player, FX_PANE_END, pn.call("center"), Vector3.UP, float(int(pn.get("pid")) % 90))
	pn.call("shatter")


func _key() -> String:
	return "L%d" % player.get_instance_id()


func _my_panes() -> Array:
	var out: Array = []
	if player == null or not player.is_inside_tree():
		return out
	var key := _key()
	for n: Node in player.get_tree().get_nodes_in_group(LhPane.GROUP):
		if is_instance_valid(n) and str(n.get("owner_key")) == key and not bool(n.get("_dead")):
			out.append(n)
	return out


## 身边的小镜 = 还能放几面
func _mini_sync() -> void:
	var b := _body()
	if b == null:
		return
	var n := 0
	for pn: Node3D in _my_panes():
		if not bool(pn.get("cage")):
			n += 1
	var cap := PANE_MAX_AW if _look_aw() else PANE_MAX
	b.call("set_minis", maxi(cap - n, 0))


# ---------- Z 棱光弹 / 七彩棱光 ----------

func _z(aw: bool) -> void:
	var b := _body()
	var from: Vector3 = b.call("core_pos") if b != null else player.center()
	var dir := aim_dir(player.air.target)
	_zcap = {}
	var length := _first_pane_dist(from, dir, Z_RANGE)
	LhFx.bolt_fx(from, dir, length, Z_SPEED, aw, 0.42)
	HeroFx.send(player, FX_BOLT, from, dir, length + (1000.0 if aw else 0.0))
	_bolts.append({"p": from, "dir": dir, "left": Z_RANGE, "gen": 0, "hit": [], "u": Z_U, "aw": aw, "from_pane": -1})
	Sfx.play("elem_light_cast", -4.0, 1.12)
	_cam(0.08, 2.0, 0.0)
	_st("z_cast", 1)


## 这条线最先碰到哪面自己的镜（多远）；没有 = max_d
func _first_pane_dist(from: Vector3, dir: Vector3, max_d: float, skip := -1) -> float:
	var best := max_d
	for pn: Node3D in _my_panes():
		if int(pn.get("pid")) == skip:
			continue
		var x: Vector3 = pn.call("seg_hit", from, from + dir * max_d)
		if x != Vector3.INF:
			best = minf(best, from.distance_to(x))
	return best


func _bolt_tick(cdt: float) -> void:
	var spawn: Array = []
	for k in range(_bolts.size() - 1, -1, -1):
		var bo: Dictionary = _bolts[k]
		var p0: Vector3 = bo["p"]
		var dir: Vector3 = bo["dir"]
		var step := minf(Z_SPEED * cdt, float(bo["left"]))
		var p1 := p0 + dir * step
		var aw := bool(bo["aw"])
		var gen := int(bo["gen"])
		var dead := false
		# 穿镜：分光
		var max_gen := 2 if aw else 1
		if gen < max_gen:
			var hit_p := Vector3.INF
			var hit_pn: Node3D = null
			for pn: Node3D in _my_panes():
				if int(pn.get("pid")) == int(bo["from_pane"]):
					continue
				var x: Vector3 = pn.call("seg_hit", p0, p1)
				if x != Vector3.INF and (hit_p == Vector3.INF or p0.distance_to(x) < p0.distance_to(hit_p)):
					hit_p = x
					hit_pn = pn
			if hit_pn != null:
				var n := (AZ_N if gen == 0 else SPLIT_N) if aw else SPLIT_N
				var fan := (AZ_FAN if gen == 0 else SPLIT_FAN) if aw else SPLIT_FAN
				var u := (AZ_U if gen == 0 else AZ2_U) if aw else SPLIT_U
				var flat := dir.normalized()      # 分出来的几道保留来光的俯仰（只绕竖轴扇开）：不然从高处射下来的光分出去全是水平的，擦着人的头顶过去
				var pid := int(hit_pn.get("pid"))
				for j in n:
					var a := lerpf(-fan, fan, float(j) / float(maxi(n - 1, 1)))
					var d2 := flat.rotated(Vector3.UP, a)
					spawn.append({"p": hit_p, "dir": d2, "left": SPLIT_RANGE, "gen": gen + 1, "hit": [], "u": u, "aw": aw, "from_pane": pid})
					LhFx.bolt_fx(hit_p, d2, _first_pane_dist(hit_p, d2, SPLIT_RANGE, pid), Z_SPEED, aw, 0.26)
				hit_pn.call("ripple", hit_p)
				LhFx.split_fx(hit_p, flat, n, aw)
				HeroFx.send(player, FX_SPLIT, hit_p, flat, float(n) + 10.0 * roundf(rad_to_deg(fan)) + (1000.0 if aw else 0.0))
				_st("splits", 1)
				_bolts.remove_at(k)
				continue
		# 打人：主弹打中第一个就停；分出来的穿透、一人封顶
		for e: Node3D in _foes():
			if (bo["hit"] as Array).has(e):
				continue
			if _seg_dist(Proj.aim_of(e), p0, p1) > Z_R + Proj.body_r(e):
				continue
			(bo["hit"] as Array).append(e)
			if gen > 0:
				var key := e.get_instance_id()
				var cap := AZ_CAP if aw else SPLIT_CAP
				if int(_zcap.get(key, 0)) >= cap:
					continue
				_zcap[key] = int(_zcap.get(key, 0)) + 1
			var info_dir := (dir + Vector3.UP * 0.1).normalized()
			if _strike(e, float(bo["u"]), {"kb": 5.0 if gen == 0 else 2.5, "stun": 0.45 if gen == 0 else 0.3, "pstun": 0.36 if gen == 0 else 0.22,
					"dir": info_dir, "ranged": true}):
				LhFx.ripple(Proj.aim_of(e), -dir, aw, gen == 0)
				_st("z_hits" if gen == 0 else "split_hits", 1)
				stat["z_u_last"] = float(bo["u"])
			if gen == 0:
				dead = true
				break
		bo["p"] = p1
		bo["left"] = float(bo["left"]) - step
		if dead or float(bo["left"]) <= 0.01:
			_bolts.remove_at(k)
	_bolts.append_array(spawn)


# ---------- Q 琉璃金身 / 不坏 ----------

func _q(aw: bool) -> void:
	_shell_t = AQ_DUR if aw else Q_DUR
	_shell_aw = aw
	_shell_warned = false
	var b := _body()
	if b != null:
		b.call("set_shell", true)
	var c := player.center()
	_shell_fx(c, aw)
	HeroFx.send(player, FX_SHELL, c, Vector3.UP, _shell_t + (1000.0 if aw else 0.0))
	_cam(0.1, 0.0, 0.0)
	_st("q_cast", 1)


static func _shell_fx(c: Vector3, aw: bool) -> void:
	if not LhFx.ok():
		return
	QiFx.wave(c, 3.0, LhFx.main(aw), 0.25, true, 0.05)
	CgFx.needles(c, Vector3.UP, 1, LhFx.main(aw), false, 2.0, 0.26, 0.08, 14)
	Vfx.space_ring(c, 1.8, LhFx.main(aw), 0.3, 0.05)
	Sfx.play("ice_form", -2.0, 0.8)


## 碎开：broken = 被破防敲碎（只炸一半）
func _shatter(broken: bool) -> void:
	if _shell_t <= 0.0:
		return
	var aw := _shell_aw
	_shell_t = 0.0
	var b := _body()
	if b != null:
		b.call("set_shell", false)
	var c := player.center()
	var u := (AQ_U if aw else Q_U) * (0.5 if broken else 1.0)
	var n := 0
	for e: Node3D in _foes_in(c, Q_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		if _strike(e, u, {"kb": 10.0, "stun": 0.5, "pstun": 0.4, "dir": (d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD) + Vector3.UP * 0.35}):
			n += 1
	var g := Vector3(c.x, maxf(floor_y(c), c.y - 3.0), c.z)
	_shatter_fx(c, g, Q_R, aw)
	HeroFx.send(player, FX_SHATTER, c, Vector3.UP, Q_R + (1000.0 if aw else 0.0))
	if aw and not broken:
		_spikes = {"g": g, "r": Q_R * 0.8, "t": 0.0, "n": 0}
		LhFx.spike_ring(g, Q_R * 0.8, 12, AQ_SPIKE_T, true)
		HeroFx.send(player, FX_SPIKES, g, Vector3.UP, Q_R * 0.8 + 100.0 * roundf(AQ_SPIKE_T) + 1000.0)
	Combat.hitstop(0.05)
	_cam(0.22, 4.0, 0.15)
	stat["shatter_u"] = u
	stat["shatter_n"] = n
	_st("shatter", 1)


static func _shatter_fx(c: Vector3, g: Vector3, r: float, aw: bool) -> void:
	if not LhFx.ok():
		return
	LhFx.shatter(c, r, aw, g + Vector3.UP * 0.2)
	CgFx.ring_warp(c, Vector3.UP, r * 0.8, LhFx.main(aw), 0.35, 0.05)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(LhFx.main(aw), 0.4), 1.6)


# ---------- R 万象琉璃（镜牢 + 光束来回折）----------

func _r_center(rng: float) -> Vector3:
	var c := player.center()
	var t: Node3D = player.air.target
	if t == null or not Proj.alive(t) or Proj.aim_of(t).distance_to(c) > rng + Proj.body_r(t):
		t = _nearest_foe(c, rng)
	if t != null:
		return Proj.aim_of(t)
	var f := player.air._fwd() as Vector3
	f.y = 0.0
	return c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * R_AHEAD


static func _cage_warn_fx(g: Vector3, r: float, aw: bool) -> void:
	if not LhFx.ok():
		return
	QiFx.wave(g + Vector3.UP * 0.2, r * 1.15, LhFx.main(aw), 0.32, true, 0.05)
	for i in 6:
		var a := TAU * float(i) / 6.0
		Vfx.glint(g + Vector3(cos(a), 0.3, sin(a)) * r, LhFx.prism(aw, i), 0.9)


func _locked_center(rng: float) -> Vector3:
	var p := _r_lock if _r_lock != Vector3.INF else _r_center(rng)
	_r_lock = Vector3.INF
	return p


func _r() -> void:
	var ctr := _locked_center(R_RANGE)
	var gy := floor_y(ctr)
	var base_y := maxf(gy, ctr.y - 1.8)
	var me := player.center()
	var a0 := atan2(me.z - ctr.z, me.x - ctr.x)
	_cage = {"c": Vector3(ctr.x, base_y + 1.8, ctr.z), "t": 0.0, "spawned": 0, "seg": 0, "panes": [], "a0": a0, "aw": false, "u": 0.0, "hits": 0}
	QiFx.wave(Vector3(ctr.x, base_y + 0.2, ctr.z), R_RING * 1.3, LhFx.main(false), R_GROW, true, 0.05)
	HeroFx.send(player, FX_CAGE, Vector3(ctr.x, base_y, ctr.z), Vector3.UP, R_RING)
	_st("r_cast", 1)


func _cage_tick(cdt: float) -> void:
	var cg: Dictionary = _cage
	cg["t"] = float(cg["t"]) + cdt
	var t := float(cg["t"])
	var ctr: Vector3 = cg["c"]
	var base_y := ctr.y - 1.8
	# 0.6 秒里一面面长出来（从离我最近那面开始）
	while int(cg["spawned"]) < 6 and t >= float(int(cg["spawned"])) * (R_GROW / 6.0):
		var k := int(cg["spawned"])
		var a := float(cg["a0"]) + TAU * float(k) / 6.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var pn := _pane_new(Vector3(ctr.x, base_y, ctr.z) + out * R_RING, out, R_LIFE, false, true)
		(cg["panes"] as Array).append(weakref(pn) if pn != null else null)
		cg["spawned"] = k + 1
	# 光束：六折、每一折都是穿过圈心的一条直径（镜 k → 对面 k+3，k 每折转 1 面 = 一个转着的米字），困在圈心的人每一折都挨
	while int(cg["seg"]) < 6 and t >= R_GROW + float(int(cg["seg"]) + 1) * R_GAP:
		var s := int(cg["seg"])
		var ka := (s * 4) % 6
		var a_p := _cage_pt(cg, ka)
		var b_p := _cage_pt(cg, (ka + 3) % 6)
		if s == 0:
			var b := _body()
			var sp: Vector3 = b.call("core_pos") if b != null else player.center()
			LhFx.ray(sp, a_p, false, 0.42, 0.1, 0.16)
			HeroFx.send(player, FX_BEAM, sp, a_p - sp, 0.0)
		_beam_seg(a_p, b_p, s + 1, R_U, R_W, false)
		cg["seg"] = s + 1
	if int(cg["seg"]) >= 6:
		stat["r_u"] = float(cg["u"])
		stat["r_hits"] = int(cg["hits"])
		_cage = {}
		_st("r_done", 1)


func _cage_pt(cg: Dictionary, k: int) -> Vector3:
	var a := float(cg["a0"]) + TAU * float(k) / 6.0
	return (cg["c"] as Vector3) + Vector3(cos(a), 0.0, sin(a)) * (R_RING - 0.2)


## 光束一折：a → b 粗光 + 两头镜面彩光 + 折点立着的空间波动；线上的人挨 u（每段每人一次）
func _beam_seg(a: Vector3, b: Vector3, k: int, u: float, w: float, aw: bool) -> void:
	LhFx.ray(a, b, aw, 0.55, 0.12, 0.18)
	var dn := (b - a).normalized()
	CgFx.ring_warp(a, dn, 1.4, LhFx.main(aw), 0.28, 0.05)
	LhFx.split_fx(b, dn, 3, aw)
	HeroFx.send(player, FX_BEAM, a, b - a, float(k) + (1000.0 if aw else 0.0))
	var n := 0
	for e: Node3D in _foes():
		if _seg_dist(Proj.aim_of(e), a, b) <= w + Proj.body_r(e):
			if _strike(e, u, {"kb": 2.0, "stun": 0.3, "pstun": 0.24, "dir": dn, "ranged": true}):
				n += 1
				LhFx.ripple(Proj.aim_of(e), -dn, aw)
	if not _cage.is_empty():
		_cage["u"] = float(_cage["u"]) + (u if n > 0 else 0.0)
		_cage["hits"] = int(_cage["hits"]) + n
	if not _fin.is_empty():
		_fin["u"] = float(_fin["u"]) + (u if n > 0 else 0.0)
	_cam(0.05, 0.0, 0.0)
	Sfx.play("ice_spike", -10.0, 1.6 + 0.05 * float(k))


# ---------- 终结 万华镜狱（镜穹 + 光折 12 次 + 塌）----------

func _fin_go() -> void:
	var ctr := _locked_center(F_RANGE)
	var gy := floor_y(ctr)
	var base_y := maxf(gy, ctr.y - 1.8)
	var c0 := Vector3(ctr.x, base_y, ctr.z)
	var panes: Array = []
	for k in 8:
		var a := TAU * float(k) / 8.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var pn := _pane_new(c0 + out * F_RING, out, 3.0, true, true)
		panes.append(weakref(pn) if pn != null else null)
	for k in 4:
		var a2 := TAU * float(k) / 4.0 + PI * 0.25
		var out2 := Vector3(cos(a2), 0.0, sin(a2))
		var pn2 := _pane_new(c0 + out2 * F_TOP_R + Vector3.UP * F_TOP_H, out2, 3.0, true, true, F_TILT)
		panes.append(weakref(pn2) if pn2 != null else null)
	_fin = {"c": c0 + Vector3.UP * 1.8, "g": c0, "t": 0.0, "seg": 0, "panes": panes, "u": 0.0, "last": 0}
	QiFx.wave(c0 + Vector3.UP * 0.3, F_RING * 1.3, LhFx.main(true), 0.6, true, 0.06)
	HeroFx.send(player, FX_FIN_DOME, c0, Vector3.UP, F_RING)
	Sfx.fin("liuli_huti", F_GAP * float(F_BEAMS) + 0.1)
	_cam(0.15, 0.0, 0.0)
	_st("fin_cast", 1)


func _fin_tick(cdt: float) -> void:
	var f: Dictionary = _fin
	f["t"] = float(f["t"]) + cdt
	var t := float(f["t"])
	var start := 0.3
	while int(f["seg"]) < F_BEAMS and t >= start + float(int(f["seg"]) + 1) * F_GAP:
		var s := int(f["seg"])
		# 前八折：下圈八面两两对穿（直径）；后四折：上圈四面斜着穿到下圈对面 —— 每一折都穿过穹心
		var ia := (s * 3) % 8 if s < 8 else 8 + (s - 8)
		var ib := (ia + 4) % 8 if s < 8 else ((s - 8) * 2 + 1 + 4) % 8
		var a_p := _fin_pt(f, ia)
		var b_p := _fin_pt(f, ib)
		if s == 0:
			var b := _body()
			var sp: Vector3 = b.call("core_pos") if b != null else player.center()
			LhFx.ray(sp, a_p, true, 0.42, 0.1, 0.16)
			HeroFx.send(player, FX_BEAM, sp, a_p - sp, 1000.0)
		_beam_seg(a_p, b_p, s + 1, F_BEAM_U, 1.6, true)
		f["seg"] = s + 1
	if int(f["seg"]) >= F_BEAMS and t >= start + float(F_BEAMS + 1) * F_GAP + 0.15:
		_fin_crush()


func _fin_pt(f: Dictionary, k: int) -> Vector3:
	var ps: Array = f["panes"]
	var w: Variant = ps[k] if k < ps.size() else null
	var pn: Node3D = (w as WeakRef).get_ref() as Node3D if w is WeakRef else null
	if pn != null and is_instance_valid(pn):
		var pc: Vector3 = pn.call("center")
		return pc.lerp(f["c"] as Vector3, 0.08)
	return f["c"]


func _fin_crush() -> void:
	var f: Dictionary = _fin
	_fin = {}
	var c: Vector3 = f["c"]
	var g: Vector3 = f["g"]
	# 镜穹往里塌：每面镜子飞向穹心、缩小，然后碎
	for w: Variant in f["panes"]:
		var pn: Node3D = (w as WeakRef).get_ref() as Node3D if w is WeakRef else null
		if pn != null and is_instance_valid(pn):
			var tw := pn.create_tween()
			tw.set_parallel(true)
			tw.tween_property(pn, "global_position", c - Vector3.UP * 1.0 + (pn.global_position - c) * 0.25, 0.14).set_ease(Tween.EASE_IN)
			tw.tween_property(pn, "scale", Vector3.ONE * 0.4, 0.14)
			tw.chain().tween_callback(pn.shatter)
	var n := 0
	var tot := 0.0
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - c.x, ep.z - c.z).length() > F_CRUSH_R + Proj.body_r(e) or ep.y - g.y > 8.0 or ep.y < g.y - 2.0:
			continue
		var d := Vector3(ep.x - c.x, 0.0, ep.z - c.z)
		if _strike(e, F_U, {"kb": 16.0, "stun": 1.1, "pstun": 0.75, "heavy": true, "brk": true, "launch": "up",
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) + Vector3.UP * 0.7).normalized()}):
			n += 1
			tot += F_U
	_fin_crush_fx(c, g, F_CRUSH_R)
	HeroFx.send(player, FX_FIN_CRUSH, c, Vector3.UP, F_CRUSH_R)
	if c.y - floor_y(c) < 3.0:
		blast(g, 4.0, 1.2)
	Combat.hitstop(0.12)
	_cam(0.5, 9.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	LhFx.manga(c, 0.18)
	stat["fin_hits"] = n
	stat["fin_u"] = float(f["u"]) + tot
	_st("fin_land", 1)
	finish_all()


static func _fin_crush_fx(c: Vector3, g: Vector3, r: float) -> void:
	if not LhFx.ok():
		return
	LhFx.shatter(c, r * 0.9, true, g + Vector3.UP * 0.3)
	LhFx.spike_ring(g, r * 0.6, 14 if not Vfx.lite else 9, 1.2, true)
	QiFx.wave(g + Vector3.UP * 0.3, r * 2.0, LhFx.main(true), 0.45, false, 0.06)
	CgFx.ring_warp(g + Vector3.UP * 0.2, Vector3.UP, r * 1.4, LhFx.main(true), 0.5, 0.07)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(LhFx.main(true), 0.4), 2.6)
	Vfx.dust(g, 16 if not Vfx.lite else 9, 6.0, 1.4)
	if not Vfx.lite:
		Vfx.space_crack(c, LhFx.main(true), 3.0, 5, 0.5, 0.4)
	Sfx.play("ice_shatter", 0.0, 0.7)
	Sfx.play("quake", -3.0, 0.8)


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


func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	d = d.normalized()
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": str(opt.get("launch", "")), "dir": d}
	if bool(opt.get("ranged", false)):
		info["ranged"] = true
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0


# ---------- 每帧 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)
	if not _aim.is_empty():
		if not _fruit_on() or player.dead:
			_aim_clear()
		else:
			_aim_update(dt)
	if _shell_t > 0.0:
		_shell_t = maxf(_shell_t - cdt, 0.0)
		if _shell_t <= Q_WARN and not _shell_warned:
			_shell_warned = true
			var b := _body()
			if b != null:
				b.call("flash", 2.0)
			QiFx.wave(player.center(), Q_R, LhFx.main(_shell_aw), Q_WARN, true, 0.05)
		if _shell_t <= 0.0:
			_shell_t = 0.0001
			_shatter(false)
	if not _spikes.is_empty():
		_spikes["t"] = float(_spikes["t"]) + cdt
		var due := int(float(_spikes["t"]) / 0.5)
		while int(_spikes["n"]) < due and int(_spikes["n"]) < int(AQ_SPIKE_T / 0.5):
			_spikes["n"] = int(_spikes["n"]) + 1
			var g: Vector3 = _spikes["g"]
			for e: Node3D in _foes():
				var ep := Proj.aim_of(e)
				if Vector2(ep.x - g.x, ep.z - g.z).length() <= float(_spikes["r"]) + 0.8 and ep.y - g.y < 2.6:
					var info := {"dmg": units(AQ_SPIKE_U), "kb": 0.0, "stun": 0.0, "pstun": 0.0, "chip": true, "heavy": false, "launch": "",
						"dir": Vector3.UP, "contact": ep}
					if _hit_one(e, info) >= 0:
						_st("spike_hits", 1)
		if float(_spikes["t"]) >= AQ_SPIKE_T:
			_spikes = {}
	if not _bolts.is_empty():
		_bolt_tick(cdt)
	if not _cage.is_empty():
		_cage_tick(cdt)
	if not _fin.is_empty():
		_fin_tick(cdt)
	# 举盾（护体）：盾举到身前
	var air := player.air
	if air.state == air.A.GUARD:
		var b2 := _body()
		if b2 != null:
			b2.call("raise", 1.0)
	_mini_sync()
	if not _evs.is_empty():
		var due2: Array = []
		for k in range(_evs.size() - 1, -1, -1):
			var ev: Array = _evs[k]
			ev[0] = float(ev[0]) - cdt
			if float(ev[0]) <= 0.0:
				_evs.remove_at(k)
				due2.append(ev)
		due2.reverse()
		for ev: Array in due2:
			if int(ev[1]) == _gen and _fruit_on():
				(ev[2] as Callable).call()


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func _reset_state() -> void:
	_aim_clear()
	_r_lock = Vector3.INF
	_evs.clear()
	_bolts.clear()
	_place_q = []
	_cage = {}
	_fin = {}
	_spikes = {}
	if _shell_t > 0.0:
		_shell_t = 0.0
		var b := _body()
		if b != null:
			b.call("set_shell", false)


func _panes_clear() -> void:
	for pn: Node3D in _my_panes():
		_pane_end(pn)


func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_reset_state()
	_panes_clear()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


static func _end_fx(c: Vector3) -> void:
	if LhFx.ok():
		QiFx.wave(c, 2.6, LhFx.main(false), 0.25, false, 0.03)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _body() -> Node3D:
	return LhShield.of(player.hero) if player != null and player.hero != null else null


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
	var aw := roll >= 1000.0 and kind != FX_PANE
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			var bd := LhShield.near(pos, 2.5)
			_eat_fx(pos, bd.call("core_pos") if bd != null else pos, aw)
		FX_END:
			_end_fx(pos)
		FX_PANE:
			var r := roll
			var tilt := r >= 4000.0
			if tilt:
				r -= 4000.0
			var cage := r >= 2000.0
			if cage:
				r -= 2000.0
			var paw := r >= 1000.0
			if paw:
				r -= 1000.0
			var id := int(r / 10.0)
			var life := fmod(r, 10.0)
			LhPane.spawn(pos, dir, maxf(life, 1.0), paw, id, "R", cage, false, F_TILT if tilt else 0.0)
		FX_PANE_END:
			var pn := LhPane.find_near(pos, int(round(v)), 4.0)
			if pn != null:
				pn.call("shatter")
		FX_PANE_HIT:
			var pn2 := LhPane.find_near(pos, 0, 4.0)
			if pn2 != null:
				pn2.call("ripple", pos)
			else:
				LhFx.ripple(pos, -dir, false)
		FX_BOLT:
			LhFx.bolt_fx(pos, dir, v, Z_SPEED, aw, 0.42)
			Sfx.play("elem_light_cast", -8.0, 1.12)
		FX_SPLIT:
			var iv := int(round(v))
			var n := iv % 10
			var fan := deg_to_rad(float(iv / 10))
			for j in n:
				var a := lerpf(-fan, fan, float(j) / float(maxi(n - 1, 1)))
				LhFx.bolt_fx(pos, dir.rotated(Vector3.UP, a), SPLIT_RANGE, Z_SPEED, aw, 0.26)
			LhFx.split_fx(pos, dir, n, aw)
		FX_SHELL:
			_shell_fx(pos, aw)
		FX_SHATTER:
			_shatter_fx(pos, pos - Vector3.UP * 0.9, v, aw)
		FX_CAGE:
			QiFx.wave(pos + Vector3.UP * 0.2, v * 1.3, LhFx.main(aw), R_GROW, true, 0.05)
		FX_BEAM:
			LhFx.ray(pos, pos + dir, aw, 0.55, 0.12, 0.18)
			if int(round(v)) > 0:
				LhFx.split_fx(pos + dir, dir.normalized(), 3, aw)
		FX_BLOCK:
			LhFx.ripple(pos, -dir, false, true)
		FX_AWK:
			_awk_fx(pos, v)
		FX_CAGE_WARN:
			_cage_warn_fx(pos, v, aw)
		FX_FIN_DOME:
			QiFx.wave(pos + Vector3.UP * 0.3, v * 1.3, LhFx.main(true), 0.6, true, 0.06)
		FX_FIN_CRUSH:
			var g := pos - Vector3.UP * 1.8
			if Vfx.root != null and Vfx.root.is_inside_tree():
				for n2: Node in Vfx.root.get_tree().get_nodes_in_group(LhPane.GROUP):
					if is_instance_valid(n2) and str(n2.get("owner_key")) == "R" and (n2 as Node3D).global_position.distance_to(pos) < v + 4.0:
						n2.call("shatter")
			_fin_crush_fx(pos, g, v)
		FX_M1:
			var step := int(round(v)) % 10
			_m1_fx(pos, dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD, step, aw, pos - Vector3.UP * 1.0)
		FX_SPIKES:
			var iv2 := int(round(v))
			LhFx.spike_ring(pos, float(iv2 % 100), 12, float(iv2 / 100), aw)


## 预热：晶体件两套配色 + 棱彩四色 + 预览线材质（hero_fx.warm 按号段自动调）
static func warm_nodes() -> Array:
	return LhFx.warm_nodes()
