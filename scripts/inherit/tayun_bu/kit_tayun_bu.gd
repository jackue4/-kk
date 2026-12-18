extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「踏云步」的技能脚本（2026-12-02，凡阶 · 护；设计 _tasks/inherit/tayun_bu/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 TayunBuKit），air_melee._layer_moves = def_tayun_bu.DEF.moves。号段 2320~2349。
##
## 独有 3C「踏云跳」（DESIGN 第六节，接口 framework.md 第十一节）：
##   · drive_move：传承中空战有重力（13 米/秒²、下落封顶 18）；水平 = 摇杆 × 空战速度（镜头俯仰不再带人上下飞）；落地 land_now；落到自己的云上站住、踏数回满
##   · jump_press：空战里按跳 = 踏云（vy 10、水平 = 摇杆 × 9）：脚下生一朵能站的云（4 秒）、+1 云势；三踏，落地 / 站云回满、空中每 2 秒回 1
##   · cam_req：取景中心慢半拍（lag 0.45：一踏人先蹿上去、镜头再跟上）、拉远 1.15、抬高 0.4、下落快时视野 +4
##   · btn_text / btn_act：触屏空战里「飞」那颗写「踏N」（N = 剩几踏）、发 jump
##   · 第 17 位 = 踏云中（远端脚下云鼓亮）
## 核心「云势」：每踏 +1（最多 3，4 秒不踏就散）；落云踏 / 九天踏一口吃掉（每层 +0.1）；踏云腿踢中 = 踩头弹起（+1 云势、回 1 踏），不吃云势（DESIGN 第三节的标准连段）。
## 招式都是 "show"：踏云腿走框架的吸附冲刺，其余（下踩、九天踏、流云千踏、九霄踏月）的位移由 _tick 写 air.drive_vel，到点自己收招（air._to_idle）。
## 延时的东西一律认 _gen；传承结束时场上自己的云全部散掉。故意不写 class_name。

const Def := preload("res://scripts/inherit/tayun_bu/def_tayun_bu.gd")
const Look := preload("res://scripts/inherit/tayun_bu/look_tayun_bu.gd")
const TbFx := preload("res://scripts/inherit/tayun_bu/tb_fx.gd")
const TbCloud := preload("res://scripts/inherit/tayun_bu/tb_cloud.gd")
const TbBody := preload("res://scripts/inherit/tayun_bu/tb_body.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 2320
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 脚下，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_STEP := FX0 + 2      # 踏一下（生云）：pos 云顶，roll = 云半径 + 100 × 秒数 + 1000 × 觉醒
const FX_KICK := FX0 + 3      # 飞踢：pos 起点，dir = 终点 − 起点，roll = 1 踢中 + 1000 × 觉醒
const FX_STOMP := FX0 + 4     # 落地震波：pos 落点，roll = 半径 + 100 × 大招 + 1000 × 觉醒
const FX_STAIR := FX0 + 5     # 云梯：pos 第一朵云顶，dir = 一级的位移，roll = 朵数 + 100 × 秒数
const FX_LEAP := FX0 + 6      # 九天踏 / 九霄踏月起跳：pos 起跳点，dir = 落点 − 起跳点，roll = 预警秒数 + 1000 × 觉醒
const FX_SEA := FX0 + 7       # 云海：pos 中心（地面），roll = 半径 + 100 × 秒数
const FX_MOON := FX0 + 8      # 新月：pos 月心，dir = 朝向，roll = 停留秒数
const FX_PILLAR := FX0 + 9    # 云柱（天柱踏）：pos 地面，roll = 高度 + 1000 × 觉醒

# ---------- 3C：踏云跳 ----------
const G := 13.0               # 空战重力（地面 24 的 0.55 倍）
const FALL_MAX := 18.0
const STEP_VY := 10.0
const STEP_VH := 9.0
const STEPS := 3
const STEP_REGEN := 2.0
const MOM_MAX := 3
const MOM_KEEP := 4.0
const MOM_U := 0.1
const CLOUD_R := 1.1          # 踏出来的云 2.2 米
const CLOUD_LIFE := 4.0
const H_ACC := 30.0           # 空中水平加速度（有惯性，但能拐）
const H_CARRY := 14.0         # 招式收掉时带进自由落体的水平速度上限
const CAM_LAG := 0.45

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.5
const E_RANGE := 10.0
const E_BOUNCE := 10.0
const Z_U := 0.6
const Z_R := 3.0
const Z_V := 40.0
const Z_RANGE := 14.0
const Z_BOUNCE_H := 8.0
const Q_U := 0.2
const Q_R := 2.5
const Q_N := 4
const Q_DX := 3.0
const Q_DY := 2.0
const Q_LIFE := 5.0
const Q_MOM := 2
const R_U := 0.7
const R_CAP := 0.96
const R_R := 3.5
const R_UP := 12.0
const R_UP_T := 0.45
const R_HANG := 0.15
const R_RANGE := 20.0
const R_FWD := 12.0
const R_FALL_V := 42.0
const R_REC := 0.4
const AE_U := 0.4
const AE_PEOPLE := 3
const AE_SAME := 2
const AE_RANGE := 12.0
const AE_DASH := 0.16
const AE_BOUNCE_T := 0.16
const AZ_U := 0.5
const AZ_PILLAR_U := 0.6
const AQ_R := 5.0
const AQ_LIFE := 6.0
const AQ_TICK := 0.6
const AQ_PSTUN := 0.12
const CTRL_U := 0.02           # 纯控制的命中包带的象征伤害（0 伤害会被联机那边丢掉）
const AR_U := 1.8
const AR_R := 6.0
const AR_TOP := 25.0
const AR_STEP_T := 0.24
const AR_HANG := 0.35
const AR_FALL_V := 55.0

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位，不含云势）
const U := [[E_U, AE_U * AE_SAME], [Z_U, AZ_U + AZ_PILLAR_U], [Q_U, 0.0], [R_U, AR_U]]

var _steps := STEPS
var _regen := 0.0
var _mom := 0
var _mom_t := 0.0
var _clouds: Array = []       # 本机的能站的云（tb_cloud.gd）
var _on_cloud: Variant = null
var _air_prev := false        # 上一帧是 drive_move 接管的
var _act := {}                # 正在放的、位移由这里驱动的招：kind = bounce / z / r / ae / ar / rec
var _sea := {}                # 云海
var _form_on := false
var stand_t := 0.0            # 走查：在云上站了多久
var step_at := -10.0          # 走查：最后一踏的时刻（秒）
var last_warn := Vector3.INF  # 走查：最近一次落点预警圈的圆心
var last_land := Vector3.INF  # 走查：最近一次砸地的落点
var r_peak := 0.0             # 走查：九天踏 / 九霄踏月最高离地多少
var _trail_until := 0.0       # 踏完这一小段脚下一路冒云（升起的轨迹）
var _trail_acc := 0.0


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


# ---------- 给走查 / 界面 ----------

func steps() -> int:
	return _steps


func mom() -> int:
	return _mom


func clouds() -> Array:
	return _clouds.filter(func(c: Variant) -> bool: return is_instance_valid(c) and bool((c as Node).call("standable")))


func on_cloud() -> bool:
	return _on_cloud != null and is_instance_valid(_on_cloud)


func act_kind() -> String:
	return str(_act.get("kind", ""))


func sea_on() -> bool:
	return not _sea.is_empty()


## 走查：直接设踏数（回踏的计时从头算）/ 云势
func tb_set_steps(n: int) -> void:
	_steps = clampi(n, 0, STEPS)
	_regen = STEP_REGEN if _steps < STEPS else 0.0


func tb_set_mom(n: int) -> void:
	_set_mom(clampi(n, 0, MOM_MAX))
	_mom_t = MOM_KEEP


## 走查：踏数回满、云势清、场上的云收掉
func tb_refill() -> void:
	_clear_clouds(false)
	_sea_end()
	_steps = STEPS
	_regen = 0.0
	_set_mom(0)
	_act_end()


# ---------- 3C：重力 / 踏云 / 站云 ----------

func drive_move(dt: float, want: Vector3) -> Variant:
	if not _fruit_on() or player.st != Player.St.AIR or player.dead:
		_air_prev = false
		_on_cloud = null
		return null
	var v := player.velocity
	if not _air_prev:
		# 刚接手（刚腾空 / 招式刚收）：带过来的水平速度封顶（吸附冲刺的 46 米/秒别带进来）
		var hv0 := Vector3(v.x, 0.0, v.z).limit_length(H_CARRY)
		v = Vector3(hv0.x, v.y, hv0.z)
	_air_prev = true
	var vy := v.y
	# 刚腾空（地面按跳 / 出招切进空战）那 0.5 秒的上托照给
	if want.y > 0.0 and float(player.get("_air_t")) < Player.AIR_RISE:
		vy = maxf(vy, want.y)
	var hw := stick_dir(true) * Player.AIR_SPEED * (Player.AIR_SPRINT if player.sprinting() else 1.0) * player.air.move_mul()
	var hv := Vector3(v.x, 0.0, v.z).move_toward(hw, H_ACC * dt)
	var y := player.global_position.y
	# 落到自己的云上：站住（这一帧落到顶面）、踏数回满
	if vy <= 0.5:
		var c: Variant = _cloud_under(y, vy * dt)
		if c != null:
			var top := float((c as Node).call("top_y"))
			if _on_cloud == null:
				_st("cloud_land")
			_on_cloud = c
			stand_t += dt
			_refill_steps()
			return Vector3(hv.x, clampf((top - y) / maxf(dt, 1e-3), -24.0, 24.0), hv.z)
	_on_cloud = null
	stand_t = 0.0
	# 落地：回地面状态（踏数回满）
	if vy <= 0.5 and (bool(player.call("_touching_floor")) or alt() < 0.06):
		land_now(true)
		_refill_steps()
		_air_prev = false
		_st("land")
		return Vector3(hv.x, -2.0, hv.z)
	vy = maxf(vy - G * dt, -FALL_MAX)
	return Vector3(hv.x, vy, hv.z)


## 脚下（这一帧会落到 / 已经站在顶面上）的自己的云：取最高的那朵
func _cloud_under(y: float, dy: float) -> Variant:
	var best: Variant = null
	var best_top := -INF
	var p := player.global_position
	for c in _clouds:
		if not is_instance_valid(c) or not bool((c as Node).call("standable")):
			continue
		if not bool((c as Node).call("under", p)):
			continue
		var top := float((c as Node).call("top_y"))
		var gap := y - top
		if gap < -0.2 or gap + dy > 0.06:
			continue
		if top > best_top:
			best_top = top
			best = c
	return best


func _refill_steps() -> void:
	if _steps < STEPS:
		_steps = STEPS
		_regen = 0.0


## 云海上方（觉醒 Q）：踏不扣次数
func _sea_free() -> bool:
	if _sea.is_empty():
		return false
	var c: Vector3 = _sea["c"]
	var p := player.global_position
	return Vector2(p.x - c.x, p.z - c.z).length() <= float(_sea["r"]) and p.y > c.y - 1.0


func jump_press() -> bool:
	if not _fruit_on() or player.st != Player.St.AIR or player.dead or _locked():
		return false
	if not _act.is_empty():
		return false
	var air := player.air
	if air.busy():
		# 本传承的招打出去之后的收招段可以踏一下取消（落云踏 / 九天踏这类位移由 _act 驱动的不行）
		if air.state == air.A.ATTACK and bool(air.get("_hit_done")) and _is_layer(air.move_id):
			if _steps <= 0 and not _sea_free():
				_st("step_denied")
				return false
			air._to_idle()
			_st("step_cancel")
		else:
			return false
	var free := _sea_free()
	if _steps <= 0 and not free:
		_st("step_denied")
		return false
	_step(free)
	return true


## 踏一下：vy 10、水平 = 摇杆 × 9；脚下生一朵能站的云；+1 云势
func _step(free: bool) -> void:
	if not free:
		_steps -= 1
		if _regen <= 0.0:
			_regen = STEP_REGEN
	var aw := _look_aw()
	var feet := player.global_position
	var hv := stick_dir(true) * STEP_VH
	player.velocity = Vector3(hv.x, STEP_VY, hv.z)
	_air_prev = true
	_on_cloud = null
	_add_mom(1)
	var c := TbCloud.spawn(feet + Vector3.DOWN * 0.08, CLOUD_R, CLOUD_LIFE, aw, true)
	if c != null:
		_clouds.append(c)
	TbFx.step_fx(feet, aw)
	HeroFx.send(player, FX_STEP, feet + Vector3.DOWN * 0.08, Vector3.UP, CLOUD_R + 100.0 * CLOUD_LIFE + (1000.0 if aw else 0.0))
	player.air.rig.play("tb44_step")
	var b := _body()
	if b != null:
		b.call("spin")
	Sfx.play("elem_wind_cast", -8.0, 1.10)
	step_at = _now()
	_trail_until = step_at + 0.32
	_st("step")
	if free:
		_st("step_free")


func _add_mom(n: int) -> void:
	_set_mom(mini(_mom + n, MOM_MAX))
	_mom_t = MOM_KEEP


func _set_mom(n: int) -> void:
	_mom = n
	var b := _body()
	if b != null:
		b.call("set_mom", n)


## 踢招吃掉全部云势（一招吃一次）
func _eat_mom() -> int:
	var n := _mom
	_set_mom(0)
	return n


func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	var k := act_kind()
	if k == "ar":
		var st := str(_act.get("stage", ""))
		if st == "fall":
			return {"dist": 1.45, "height": 0.8, "lag": 0.25, "rate": 5.0}
		return {"dist": 1.85, "height": 2.2, "lag": 0.3, "fov": 4.0, "rate": 3.0}
	if k == "r":
		return {"dist": 1.3, "height": 0.6, "lag": 0.3}
	if player.st != Player.St.AIR:
		return {}
	var r := {"lag": CAM_LAG, "dist": 1.15, "height": 0.4}
	if player.velocity.y < -10.0:
		r["fov"] = 4.0
	return r


func btn_text(id: String) -> String:
	if id != "move" or not _fruit_on() or player.st != Player.St.AIR:
		return ""
	return "踏" if _sea_free() else "踏%d" % _steps


func btn_act(id: String) -> String:
	if id != "move" or not _fruit_on() or player.st != Player.St.AIR:
		return ""
	return "jump"


func net_bits() -> int:
	return FORM_FLAG if _fruit_on() and player.st == Player.St.AIR else 0


## 被打中时站在自己的云上：云被打散（一下），人掉下去（DESIGN 第三节 Q 的破法）
func hurt_hook(_src: Variant, _info: Dictionary) -> Dictionary:
	if _on_cloud != null and is_instance_valid(_on_cloud):
		(_on_cloud as Node).call("pop_out", true)
		_on_cloud = null
		_st("cloud_broken")
	return {}


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _act.is_empty():
		return false
	var air := player.air
	match i:
		0:
			if aw:
				var ta := near_target(AE_RANGE)
				if not air.kit_move("tb44_ae", ta, ta != null, false):
					return false
				_act = {"kind": "ae", "id": "tb44_ae", "t": 0.0, "go": false, "tgt": ta, "seg": "dash", "st": 0.0, "n": 0,
						"cnt": {}, "people": [], "from": player.center(), "gen": _gen, "vy": 0.0}
				return true
			var te := near_target(E_RANGE)
			if not air.kit_move("tb44_e", te, te != null, false):
				return false
			_act = {"kind": "e", "id": "tb44_e", "from": player.center(), "gen": _gen}
			# 蹬出去那一下：身前一圈立着的破空圈 + 气浪弧（前锋），脚下一团云
			TbFx.air_front(player.center() + aim_dir(te) * 1.2, aim_dir(te), 1.5, false)
			TbFx.burst(player.global_position, false, 0.8, 5, -0.2)
			return true
		1:
			var tz := near_target(Z_RANGE)
			var idz := "tb44_az" if aw else "tb44_z"
			if not air.kit_move(idz, tz, false, false):
				return false
			var land := _stomp_point(tz)
			var ring := TbFx.warn_ring(land, Z_R, 0.3 + 0.6, aw)
			# 缩起来那一顿：身周往里收的气（蓄势）
			QiFx.wave(player.center(), 2.6, TbFx.pal(aw)["rim"], 0.16, true, 0.045)
			last_warn = land
			_act = {"kind": "z", "id": idz, "aw": aw, "t": 0.0, "go": false, "tgt": tz, "land": land, "ring": ring, "last": player.global_position,
					"gen": _gen}
			return true
		2:
			return air.kit_move("tb44_aq" if aw else "tb44_q", near_target(20.0), false, false)
		3:
			var tr := near_target(30.0 if aw else R_RANGE)
			var idr := "tb44_ar" if aw else "tb44_r"
			if not air.kit_move(idr, tr, false, false):
				return false
			var from := player.global_position
			var f := _flat(aim_dir(tr))
			var to := from + f * R_FWD
			if tr != null:
				# 落在他脚边（朝我这侧挪一个身位，别砸进他的身体里卡住）
				var tp := tr.global_position
				var bk := Vector3(from.x - tp.x, 0.0, from.z - tp.z)
				to = tp + (bk.normalized() * (Proj.body_r(tr) + 0.55) if bk.length_squared() > 1e-4 else Vector3.ZERO)
			# 对手浮在空中：砸在他那个高度（起跳那一刻定死）；贴地 / 没目标：砸到地面
			if tr == null or tr.global_position.y - floor_y(tr.global_position) <= 1.2:
				to = Vector3(to.x, floor_y(to), to.z)
			r_peak = 0.0
			# 蓄势：脚下一朵大云压扁 + 往里收的气
			TbCloud.spawn(player.global_position + Vector3.DOWN * 0.1, 2.0 if aw else 1.6, 0.4, aw, false)
			QiFx.wave(player.global_position, 3.6 if aw else 3.0, TbFx.pal(aw)["rim"], 0.2, true, 0.05)
			player.cam.add_trauma(0.08)
			_act = {"kind": "ar" if aw else "r", "id": idr, "aw": aw, "t": 0.0, "go": false, "tgt": tr, "from": from, "land": to,
					"stage": "wait", "st": 0.0, "last": from, "gen": _gen, "ring": null, "n": 0}
			return true
	return false


func _flat(d: Vector3) -> Vector3:
	var f := Vector3(d.x, 0.0, d.z)
	return f.normalized() if f.length_squared() > 1e-4 else _flat_fwd()


func _flat_fwd() -> Vector3:
	var f := player.air._fwd()
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


## 落云踏落在哪：14 米内有目标 = 他脚边（朝我这侧挪半个身位）；没有 = 正下方往前 2 米的地面
func _stomp_point(t: Node3D) -> Vector3:
	var me := player.global_position
	if t != null and Proj.alive(t):
		var tp := t.global_position
		var hd := Vector2(tp.x - me.x, tp.z - me.z)
		if hd.length() <= Z_RANGE + 1.0:
			var back := Vector3(me.x - tp.x, 0.0, me.z - tp.z)
			back = back.normalized() * (Proj.body_r(t) + 0.55) if back.length_squared() > 1e-4 else Vector3.ZERO
			var g := tp + back
			# 2026-12-02 PvP 实测：空战里对手一般浮在离地 3 米 —— 他在空中就踩在他那个高度（踩头），只有贴地才落到地面
			if tp.y - floor_y(tp) > 1.2:
				return g
			return Vector3(g.x, floor_y(g), g.z)
	var p := me + _flat_fwd() * 2.0
	return Vector3(p.x, floor_y(p), p.z)


## 落点贴着地面吗（空中砸下来的不挖坑、不画地裂 / 石块）
func _on_ground(p: Vector3) -> bool:
	return p.y - floor_y(p) < 1.0


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_awk()
		"e":
			_kick()
		"z", "az", "r", "ar", "ae":
			if not _act.is_empty() and str(_act.get("id", "")) == id:
				_act["go"] = true
				if tag == "r" or tag == "ar":
					_leap_go()
		"q":
			_stair()
		"aq":
			_sea_begin()


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return TbBody.of(player.hero)


## 一圈判定，返回打中的人（同 hit_area，但要知道是谁）
func _hits(c: Vector3, r: float, info: Dictionary, skip: Array = []) -> Array:
	var out: Array = []
	for e in Proj.targets(player.get_tree()):
		if skip.has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - c
		if d.length() > r + Proj.body_r(e):
			continue
		var one := info.duplicate()
		if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
			one["dir"] = (d.normalized() + Vector3.UP * 0.3).normalized() if d.length_squared() > 0.01 else Vector3.UP
		one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
		if _hit_one(e, one) >= 0:
			out.append(e)
	return out


## 这一招还在放吗（被打断 / 换招了就不再驱动）
func _move_live(id: String) -> bool:
	var air := player.air
	return air.state == air.A.ATTACK and air.move_id == id


func _act_end() -> void:
	var ring: Variant = _act.get("ring")
	if ring != null and is_instance_valid(ring):
		(ring as Node).queue_free()
	_act = {}


## 往落点冲的时候被挡住了（撞到人 / 台子）：连着三帧没再靠近就当落地
func _stuck(d: float) -> bool:
	if Combat.frozen():
		return false      # 顿帧里本来就不动
	var prev := float(_act.get("pd", INF))
	_act["pd"] = d
	var n := int(_act.get("stuck", 0))
	n = n + 1 if d >= prev - 0.01 else 0
	_act["stuck"] = n
	return n >= 3


## 招式自己收掉，带着 v 交给 drive_move（弹起 / 收招）
func _release(v: Vector3, pose := "tb44_flip") -> void:
	var air := player.air
	if air.state == air.A.ATTACK:
		air._to_idle()
	if pose != "":
		air.rig.play(pose)
	air.drive_vel = v
	player.velocity = v
	_air_prev = true


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	var feet := player.global_position
	TbFx.burst(feet, aw, 1.2, 8, 0.1)
	TbFx.cloud_wave(feet, 2.6, aw, 0.5)
	var b := _body()
	if b != null:
		b.call("burst")
	HeroFx.send(player, FX_EAT, feet, Vector3.UP, 1000.0 if aw else 0.0)
	Sfx.play("elem_wind_cast", -6.0, 0.97)


## 觉醒开场：原地一踏，身下炸开一朵 4 米大云把人托起来
func _fx_awk() -> void:
	var feet := player.global_position
	var c := TbCloud.spawn(feet + Vector3.DOWN * 0.1, 2.0, 3.0, true, true)
	if c != null:
		_clouds.append(c)
	HeroFx.send(player, FX_STEP, feet + Vector3.DOWN * 0.1, Vector3.UP, 2.0 + 300.0 + 1000.0)
	TbFx.burst(feet, true, 1.6, 9, 0.2)
	TbFx.cloud_wave(feet, 4.0, true, 0.55)
	var cf := -player.cam.global_basis.z
	TbFx.halo(player.center() + cf * 1.2, cf, 3.2, true, 0.7)
	HeroFx.send(player, FX_EAT, feet, Vector3.UP, 1000.0)
	_refill_steps()
	player.cam.add_trauma(0.2)
	Sfx.play("slam", -8.0, 1.2)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("burst")
	TbFx.cloud_wave(player.global_position, 2.6, _look_aw(), 0.5)


# ---------- E 踏云腿（框架吸附冲刺；hit 那一下踢中 = 踩头弹起）----------

func _kick() -> void:
	var air := player.air
	var t: Node3D = air.target if is_instance_valid(air.target) and Proj.alive(air.target) else null
	var fwd := aim_dir(t)
	var c := player.center() + fwd * 0.9
	var from: Vector3 = _act.get("from", player.center() - fwd * 6.0)
	var info := {"dmg": units(E_U), "kb": 6.0, "stun": 0.55, "pstun": 0.4, "heavy": false, "dir": (fwd + Vector3.UP * 0.2).normalized()}
	var hits := _hits(c, 1.9, info)
	TbFx.kick_fx(from, c, false)
	HeroFx.send(player, FX_KICK, from, c - from, (1.0 if not hits.is_empty() else 0.0))
	Sfx.play("inh_tayun_bu_sig", -2.0)
	_act_end()
	if hits.is_empty():
		_st("kick_miss")
		return
	var e: Node3D = hits[0]
	var head := Proj.aim_of(e) + Vector3.UP * (Proj.body_r(e) + 0.5)
	TbFx.head_pop(head, false)
	Sfx.play("punch_heavy", -6.0, 1.2)
	Combat.hitstop(0.04, 0.02)
	player.cam.add_trauma(0.16)
	_steps = mini(_steps + 1, STEPS)
	_add_mom(1)
	_st("kick_hit")
	_act = {"kind": "bounce", "id": "tb44_e", "t": 0.0, "vy": E_BOUNCE, "back": -fwd, "gen": _gen}


func _tick_bounce(dt: float) -> void:
	_act["t"] = float(_act["t"]) + dt
	var vy := float(_act["vy"]) - G * dt
	_act["vy"] = vy
	var back: Vector3 = _act["back"]
	var v := Vector3(back.x * 2.5, vy, back.z * 2.5)
	if not _move_live(str(_act["id"])):
		player.velocity = v
		_act = {}
		return
	player.air.drive_vel = v
	if float(_act["t"]) >= 0.1:
		_act = {}
		_release(v)


# ---------- Z 落云踏 / 觉醒 Z 天柱踏 ----------

func _tick_stomp(dt: float) -> void:
	var id := str(_act["id"])
	if not _move_live(id):
		_act_end()
		return
	if not bool(_act["go"]):
		player.air.drive_vel = Vector3.ZERO
		return
	_act["t"] = float(_act["t"]) + dt
	var land: Vector3 = _act["land"]
	var p := player.global_position
	var to := land - p
	var step := Z_V * dt
	var aw := bool(_act["aw"])
	# 一路：每 4 米（手机 7 米）一处前锋（立着的破空圈 + 气浪弧），每 1 米一团云尾
	var last: Vector3 = _act["last"]
	if p.distance_to(last) >= (7.0 if Vfx.lite else 4.0):
		TbFx.air_front(player.center(), to.normalized() if to.length_squared() > 0.01 else Vector3.DOWN, 1.6, aw)
		_act["last"] = p
	var tp: Vector3 = _act.get("tp", p)
	if p.distance_to(tp) >= 1.0:
		TbFx.cloud_trail(tp + Vector3.UP * 0.6, p + Vector3.UP * 0.6, aw, 0.6, 1.0, 0.5)
		_act["tp"] = p
	elif not _act.has("tp"):
		_act["tp"] = p
	if to.length() <= step * 1.2 or p.y <= land.y + 0.05 or float(_act["t"]) > 1.0 or _stuck(to.length()):
		_stomp_hit()
		return
	player.air.drive_vel = to.normalized() * Z_V


func _stomp_hit() -> void:
	var aw := bool(_act["aw"])
	var land: Vector3 = _act["land"]
	var c := land + Vector3.UP * 0.6
	var mom := _eat_mom()
	var u := (AZ_U if aw else Z_U) + MOM_U * float(mom)
	var hits := _hits(c, Z_R, {"dmg": units(u), "kb": 7.0, "stun": 0.6, "pstun": 0.45, "heavy": true, "launch": "up"})
	if aw:
		# 天柱踏：目标（没有就挑打中的第一个）脚下冲起一根云柱把他顶上天
		var t: Variant = _act.get("tgt")
		var host: Node3D = t as Node3D if t != null and is_instance_valid(t) and Proj.alive(t as Node3D) and hits.has(t) else (hits[0] if not hits.is_empty() else null)
		if host != null:
			var g := Vector3(host.global_position.x, floor_y(host.global_position), host.global_position.z)
			_hit_one(host, {"dmg": units(AZ_PILLAR_U), "kb": 16.0, "stun": 0.9, "pstun": 0.6, "heavy": true, "launch": "up", "dir": Vector3.UP,
					"contact": Proj.aim_of(host)})
			TbFx.pillar(g, 6.0, true)
			HeroFx.send(player, FX_PILLAR, g, Vector3.UP, 6.0 + 1000.0)
			_st("pillar")
	if _on_ground(land):
		TbFx.impact_big(land, Z_R, aw, 0.75)
		blast(land, 1.5, 0.5)
	else:
		TbFx.stomp_fx(land, Z_R, aw)
	TbFx.linger_ring(land, Z_R * 1.15, aw, 1.0)
	HeroFx.send(player, FX_STOMP, land, Vector3.UP, Z_R + (1000.0 if aw else 0.0))
	player.cam.add_trauma(0.3)
	player.cam.fov_punch(5.0)
	if not hits.is_empty():
		Combat.hitstop(0.05, 0.03)
		player.cam.impact(0.18)
	Sfx.play("slam", -4.0, 1.1)
	Sfx.play("thud", -6.0, 0.8)
	last_land = land
	_st("stomp")
	_st("stomp_hit" if not hits.is_empty() else "stomp_miss")
	_st("mom_eaten", mom)
	_act_end()
	_steps = mini(_steps + 1, STEPS)
	_release(Vector3(0.0, sqrt(2.0 * G * Z_BOUNCE_H), 0.0))


# ---------- Q 云梯 / 觉醒 Q 云海 ----------

func _stair() -> void:
	var aw := false
	var f := _flat_fwd()
	var feet := player.global_position
	var stepv := f * Q_DX + Vector3.UP * Q_DY
	for k in Q_N:
		var c := TbCloud.spawn(feet + stepv * float(k + 1), CLOUD_R, Q_LIFE, aw, true)
		if c != null:
			_clouds.append(c)
			TbFx.burst(feet + stepv * float(k + 1), aw, 0.7, 3, 0.2)
	HeroFx.send(player, FX_STAIR, feet + stepv, stepv, float(Q_N) + 100.0 * Q_LIFE)
	_refill_steps()
	_steps = STEPS
	_add_mom(Q_MOM)
	var cc := player.center()
	var hits := _hits(cc, Q_R, {"dmg": units(Q_U), "kb": 10.0, "stun": 0.35, "pstun": 0.25, "heavy": false})
	TbFx.burst(cc, aw, 1.5, 9, 0.1)
	QiFx.wave(feet, Q_R * 1.2, TbFx.PAL["rim"], 0.4, false, 0.04)
	HeroFx.send(player, FX_EAT, feet, Vector3.UP, 0.0)
	Sfx.play("elem_wind_cast", -5.0, 1.00)
	_st("stair")
	_st("stair_hit", hits.size())


func _sea_begin() -> void:
	var p := player.global_position
	var c := Vector3(p.x, floor_y(p), p.z)
	_sea_end()
	var node := TbFx.sea(c, AQ_R, AQ_LIFE, true)
	_sea = {"c": c, "r": AQ_R, "t": AQ_LIFE, "tick": 0.0, "node": node, "gen": _gen}
	HeroFx.send(player, FX_SEA, c, Vector3.UP, AQ_R + 100.0 * AQ_LIFE)
	_refill_steps()
	player.cam.add_trauma(0.15)
	Sfx.play("elem_wind_cast", -4.0, 0.91)
	_st("sea")


func _tick_sea(dt: float) -> void:
	if _sea.is_empty():
		return
	if int(_sea["gen"]) != _gen:
		_sea_end()
		return
	_sea["t"] = float(_sea["t"]) - dt
	if float(_sea["t"]) <= 0.0:
		_sea = {}
		return
	_sea["tick"] = float(_sea["tick"]) - dt
	if float(_sea["tick"]) > 0.0:
		return
	_sea["tick"] = AQ_TICK
	var c: Vector3 = _sea["c"]
	var r := float(_sea["r"])
	# 云海里的人被云黏住：每 0.6 秒一顿（没有通用减速接口，DESIGN「待补接口」）
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ep := e.global_position
		if Vector2(ep.x - c.x, ep.z - c.z).length() > r + Proj.body_r(e) or ep.y - c.y > 3.0:
			continue
		# 0.02 的象征伤害：0 伤害的命中包擂台 / 联机那边整个丢掉（PvP 实测，DESIGN 第十四节），硬直就没了
		if _hit_one(e, {"dmg": units(CTRL_U), "kb": 0.0, "stun": 0.15, "pstun": AQ_PSTUN, "heavy": false, "ranged": true, "dir": Vector3.UP,
				"contact": Proj.aim_of(e)}) >= 0:
			_st("sea_tick")


func _sea_end() -> void:
	if _sea.is_empty():
		return
	var n: Variant = _sea.get("node")
	if n != null and is_instance_valid(n):
		(n as Node).queue_free()
	_sea = {}


# ---------- R 九天踏 / 觉醒 R 九霄踏月（终结）----------

func _leap_go() -> void:
	var aw := bool(_act["aw"])
	var from: Vector3 = player.global_position
	_act["from"] = from
	var land: Vector3 = _act["land"]
	var apex_y := (floor_y(from) + AR_TOP) if aw else (from.y + R_UP)
	var apex := Vector3(from.x, maxf(apex_y, from.y + 6.0), from.z)
	_act["apex"] = apex
	var fall := apex.distance_to(land) / (AR_FALL_V if aw else R_FALL_V)
	var up_t := AR_STEP_T * 3.0 if aw else R_UP_T
	var total := up_t + (AR_HANG if aw else R_HANG) + fall + 0.05
	_act["ring"] = TbFx.warn_ring(land, AR_R if aw else R_R, total, aw)
	last_warn = land
	_act["stage"] = "up"
	_act["st"] = 0.0
	HeroFx.send(player, FX_LEAP, from, land - from, total + (1000.0 if aw else 0.0))
	TbFx.burst(from, aw, 1.6, 9, -0.2)
	TbFx.cloud_wave(from, 3.4, aw, 0.45)
	CgFx.ring_warp(from + Vector3.UP * 0.3, Vector3.UP, 2.8, TbFx.pal(aw)["rim"], 0.4, 0.06)
	TbFx.air_front(player.center() + Vector3.UP * 0.8, Vector3.UP, 1.6, aw)
	Vfx.dust(from, 12, 5.0, 1.2)
	player.cam.fov_punch(6.0)
	player.cam.add_trauma(0.2)
	Sfx.play("elem_wind_cast", -5.0, 0.94)
	if aw:
		Sfx.fin("tayun_bu", total)
	if aw:
		var f := _flat(land - from)
		# 新月立在落点那一侧的前方（从身后的跟随镜头看是人背衬着一轮月；正后方会糊满屏，手册第八节）
		var mpos := apex + f * 15.0 + Vector3.DOWN * 2.5
		TbFx.moon(mpos, -f, 4.5, true, 1.8)
		HeroFx.send(player, FX_MOON, mpos, -f, 1.8)
		_st("moon")
	_st("leap")


func _tick_leap(dt: float) -> void:
	var id := str(_act["id"])
	var aw := bool(_act["aw"])
	if not _move_live(id) or int(_act["gen"]) != _gen:
		_act_end()
		return
	r_peak = maxf(r_peak, alt())
	if not bool(_act["go"]):
		player.air.drive_vel = Vector3.ZERO
		return
	_act["st"] = float(_act["st"]) + dt
	var st := str(_act["stage"])
	var from: Vector3 = _act["from"]
	var apex: Vector3 = _act["apex"]
	var p := player.global_position
	match st:
		"up":
			var T := AR_STEP_T * 3.0 if aw else R_UP_T
			var u := clampf((float(_act["st"]) + dt) / T, 0.0, 1.0)
			var y := from.y + (apex.y - from.y) * (1.0 - (1.0 - u) * (1.0 - u))
			if aw:
				# 连踏三下：每一下一朵云、一个踏的姿势
				var n := int(float(_act["st"]) / AR_STEP_T)
				if n > int(_act["n"]) - 1 and int(_act["n"]) < 3:
					var feet := p
					TbCloud.spawn(feet + Vector3.DOWN * 0.1, 1.8, 0.75, true, false)      # 0.75 秒：砸下来时镜头会穿过升起的那一柱，云得先散
					TbFx.step_fx(feet, true)
					QiFx.wave(feet, 3.4, TbFx.PAL_AW["rim"], 0.3, false, 0.05)
					HeroFx.send(player, FX_STEP, feet + Vector3.DOWN * 0.1, Vector3.UP, 1.3 + 100.0 + 1000.0)
					player.air.rig.play("tb44_step")
					Sfx.play("dodge", -6.0, 1.1 + 0.15 * float(_act["n"]))
					_act["n"] = int(_act["n"]) + 1
				var y2 := from.y + (apex.y - from.y) * (float(int(_act["n"])) / 3.0)
				y = minf(y, y2 + 0.5)
			player.air.drive_vel = Vector3(0.0, (y - p.y) / maxf(dt, 1e-3), 0.0)
			if u >= 1.0:
				_act["stage"] = "hang"
				_act["st"] = 0.0
				player.air.rig.play("tb44_meteor")
				# 最高点一顿：人背后（镜头那一侧的对面）张开一圈云环 + 一圈波动
				var cf := -player.cam.global_basis.z
				TbFx.halo(player.center() + cf * 1.3, cf, 3.0 if aw else 2.1, aw, 0.55 if aw else 0.4)
				Vfx.space_ring(player.center(), 2.4, TbFx.pal(aw)["rim"], 0.4, 0.05)
		"hang":
			player.air.drive_vel = Vector3.ZERO
			if float(_act["st"]) >= (AR_HANG if aw else R_HANG):
				_act["stage"] = "fall"
				_act["st"] = 0.0
				_act["last"] = p
				Sfx.play("elem_wind_cast", -4.0, 0.91)
		"fall":
			var land: Vector3 = _act["land"]
			var to := land - p
			var v := AR_FALL_V if aw else R_FALL_V
			var last: Vector3 = _act["last"]
			var gap := (8.0 if Vfx.lite else 4.5) if not aw else (6.0 if Vfx.lite else 3.5)
			if p.distance_to(last) >= gap:
				var dn := to.normalized() if to.length_squared() > 0.01 else Vector3.DOWN
				TbFx.air_front(player.center(), dn, 2.6 if aw else 2.0, aw, aw)
				_act["last"] = p
			var tp: Vector3 = _act.get("tp", p)
			if p.distance_to(tp) >= 1.0:
				TbFx.cloud_trail(tp + Vector3.UP * 0.6, p + Vector3.UP * 0.6, aw, 1.0 if aw else 0.7, 0.9, 0.7 if aw else 0.55)
				_act["tp"] = p
			elif not _act.has("tp"):
				_act["tp"] = p
			if to.length() <= v * dt * 1.2 or p.y <= land.y + 0.05 or float(_act["st"]) > 1.4 or _stuck(to.length()):
				_leap_hit()
				return
			player.air.drive_vel = to.normalized() * v
		"rec":
			player.air.drive_vel = Vector3.ZERO
			if float(_act["st"]) >= R_REC:
				_act_end()
				_release(Vector3.ZERO, "")


func _leap_hit() -> void:
	var aw := bool(_act["aw"])
	var land: Vector3 = _act["land"]
	var c := land + Vector3.UP * 0.6
	last_land = player.global_position
	var ring: Variant = _act.get("ring")
	if ring != null and is_instance_valid(ring):
		(ring as Node).queue_free()
	_act["ring"] = null
	if aw:
		var hits := _hits(c, AR_R, {"dmg": units(AR_U), "kb": 22.0, "stun": 1.1, "pstun": 0.9, "heavy": true, "brk": true, "launch": "up"})
		if _on_ground(land):
			TbFx.impact_big(land, AR_R, true, 1.6)
			blast(land, 4.5, 1.6)
		else:
			TbFx.stomp_fx(land, AR_R, true, true)
			if not Vfx.lite:
				Vfx.space_crack(land + Vector3.UP * 0.6, TbFx.PAL_AW["rim"], 2.4, 3, 0.5)
		TbFx.linger_ring(land, AR_R * 1.3, true, 1.6)
		TbFx.linger_ring(land, AR_R * 0.8, true, 1.2)
		HeroFx.send(player, FX_STOMP, land, Vector3.UP, AR_R + 100.0 + 1000.0)
		TbFx.manga(c)
		player.cam.slam(0.9)
		player.cam.impact(0.4)
		player.cam.add_trauma(0.7)
		Combat.hitstop(0.12, 0.05)
		Sfx.play("fist_boom", -2.0, 0.8)
		Sfx.play("quake", -4.0, 0.9)
		_st("moon_hit" if not hits.is_empty() else "moon_miss")
		_act_end()
		_release(Vector3.ZERO, "tb44_land")
		finish_all()
		return
	var mom := _eat_mom()
	var u := minf(R_U + MOM_U * float(mom), R_CAP)
	var hits2 := _hits(c, R_R, {"dmg": units(u), "kb": 12.0, "stun": 0.8, "pstun": 0.55, "heavy": true, "launch": "up"})
	if _on_ground(land):
		TbFx.impact_big(land, R_R, false, 1.0)
		blast(land, 2.4, 0.9)
	else:
		TbFx.stomp_fx(land, R_R, false, true)
	TbFx.linger_ring(land, R_R * 1.2, false, 1.3)
	HeroFx.send(player, FX_STOMP, land, Vector3.UP, R_R + 100.0)
	player.cam.slam(0.5)
	player.cam.impact(0.25)
	player.cam.add_trauma(0.35)
	if not hits2.is_empty():
		Combat.hitstop(0.07, 0.03)
	Sfx.play("slam", -3.0, 0.9)
	Sfx.play("fist_boom", -6.0, 1.0)
	_st("leap_hit" if not hits2.is_empty() else "leap_miss")
	_st("mom_eaten", mom)
	_act["stage"] = "rec"
	_act["st"] = 0.0
	player.air.drive_vel = Vector3.ZERO
	player.air.rig.play("tb44_land")


# ---------- 觉醒 E 流云千踏：一脚一脚驱动 ----------

## 下一个踢谁：先挑没踢过的（12 米内、最多三个人），都踢过了再挑还没满两脚的
func _ae_next() -> Node3D:
	var cnt: Dictionary = _act["cnt"]
	var people: Array = _act["people"]
	var best: Node3D = null
	var bd := INF
	var fresh_ok := people.size() < AE_PEOPLE
	for pass_i in 2:
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var k := int(cnt.get(e.get_instance_id(), 0))
			if pass_i == 0 and (k > 0 or not fresh_ok):
				continue
			if pass_i == 1 and (k == 0 or k >= AE_SAME):
				continue
			var d := Proj.aim_of(e).distance_to(player.center())
			if d < bd and d <= AE_RANGE + Proj.body_r(e):
				bd = d
				best = e
		if best != null:
			return best
	return null


func _tick_ae(dt: float) -> void:
	if not _move_live("tb44_ae") or int(_act["gen"]) != _gen:
		_act_end()
		return
	if not bool(_act["go"]):
		player.air.drive_vel = Vector3.ZERO
		return
	_act["st"] = float(_act["st"]) + dt
	var seg := str(_act["seg"])
	var t: Variant = _act["tgt"]
	var alive_t := t != null and is_instance_valid(t) and Proj.alive(t as Node3D)
	if seg == "dash":
		if float(_act["st"]) <= dt * 1.5:
			player.air.rig.play("tb44_kick2")
			_act["from"] = player.center()
		var left := maxf(AE_DASH - float(_act["st"]), dt)
		var aim := player.center() + _flat_fwd() * 6.0
		if alive_t:
			var tn := t as Node3D
			var tc := Proj.aim_of(tn)
			var dd := tc - player.center()
			aim = tc - dd.normalized() * (Proj.body_r(tn) + 0.6) if dd.length_squared() > 0.01 else tc
			player.air.face_yaw = atan2(-dd.x, -dd.z)
			player.air.has_face = true
		var to := aim - player.center()
		player.air.drive_vel = (to / left).limit_length(80.0)
		if float(_act["st"]) >= AE_DASH:
			_ae_kick(t as Node3D if alive_t else null)
	elif seg == "bounce":
		var vy := float(_act["vy"]) - G * dt
		_act["vy"] = vy
		player.air.drive_vel = Vector3(0.0, vy, 0.0)
		if float(_act["st"]) >= AE_BOUNCE_T:
			var nx: Node3D = _ae_next() if int(_act["n"]) < 3 else null
			if nx == null:
				_act_end()
				_release(Vector3(0.0, vy, 0.0))
				return
			_act["tgt"] = nx
			_act["seg"] = "dash"
			_act["st"] = 0.0


func _ae_kick(t: Node3D) -> void:
	var from: Vector3 = _act["from"]
	var fwd := aim_dir(t)
	var c := player.center() + fwd * 0.9
	var hit := false
	if t != null:
		var r := _hit_one(t, {"dmg": units(AE_U), "kb": 6.0, "stun": 0.5, "pstun": 0.35, "heavy": false, "dir": (fwd + Vector3.UP * 0.2).normalized(),
				"contact": Proj.aim_of(t) - fwd * minf(Proj.body_r(t), 0.8)})
		hit = r >= 0
	TbFx.kick_fx(from, c, true)
	HeroFx.send(player, FX_KICK, from, c - from, (1.0 if hit else 0.0) + 1000.0)
	Sfx.play("whoosh_fist", -6.0, 1.4 + 0.1 * float(_act["n"]))
	_act["n"] = int(_act["n"]) + 1
	if hit:
		var cnt: Dictionary = _act["cnt"]
		var key := t.get_instance_id()
		if int(cnt.get(key, 0)) == 0:
			(_act["people"] as Array).append(key)
		cnt[key] = int(cnt.get(key, 0)) + 1
		TbFx.head_pop(Proj.aim_of(t) + Vector3.UP * (Proj.body_r(t) + 0.5), true)
		Sfx.play("punch_heavy", -6.0, 1.3)
		Combat.hitstop(0.035, 0.02)
		player.cam.add_trauma(0.14)
		_steps = mini(_steps + 1, STEPS)
		_add_mom(1)
		_st("ae_hit")
	else:
		_st("ae_miss")
	player.air.rig.play("tb44_flip")
	_act["seg"] = "bounce"
	_act["st"] = 0.0
	_act["vy"] = 8.0
	if not hit:
		_act["n"] = 3      # 踢空就收


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_tick_res(dt)
	_tick_trail(dt)
	if not _act.is_empty():
		match str(_act.get("kind", "")):
			"bounce":
				_tick_bounce(dt)
			"z":
				_tick_stomp(dt)
			"r", "ar":
				_tick_leap(dt)
			"ae":
				_tick_ae(dt)
			"e":
				if not _move_live("tb44_e"):
					_act_end()
	_tick_sea(dt)


## 踏完那 0.32 秒：脚下每隔一点冒一团云，人蹿上去的轨迹留在空中（按真实时间、手机档稀一半）
func _tick_trail(dt: float) -> void:
	if _now() > _trail_until or player.st != Player.St.AIR:
		return
	_trail_acc += dt
	var gap := 0.08 if Vfx.lite else 0.045
	while _trail_acc >= gap:
		_trail_acc -= gap
		TbFx.puff(player.global_position + Vector3(randf_range(-0.2, 0.2), -0.15, randf_range(-0.2, 0.2)), _look_aw(), randf_range(0.36, 0.5), 0.5)


func _tick_res(dt: float) -> void:
	if player.st != Player.St.AIR:
		_refill_steps()
	elif _steps < STEPS:
		_regen -= dt
		if _regen <= 0.0:
			_steps += 1
			_regen = STEP_REGEN if _steps < STEPS else 0.0
	if _mom > 0:
		_mom_t -= dt
		if _mom_t <= 0.0:
			_set_mom(0)
	var i := 0
	while i < _clouds.size():
		if not is_instance_valid(_clouds[i]):
			_clouds.remove_at(i)
		else:
			i += 1
	var b := _body()
	if b != null:
		b.call("set_steps", _steps)
	var fo := player.st == Player.St.AIR
	if fo != _form_on:
		_form_on = fo
		Look.set_form(player.hero, fo, _look_aw())


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear_clouds(false)
	_act = {}
	_sea = {}
	_steps = STEPS
	_regen = 0.0
	_mom = 0
	_mom_t = 0.0
	_air_prev = false
	_form_on = false
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_clear_clouds(true)
	_sea_end()
	_act_end()
	_air_prev = false
	_on_cloud = null
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _clear_clouds(burst: bool) -> void:
	for c in _clouds:
		if is_instance_valid(c):
			if burst:
				(c as Node).call("pop_out", true)
			else:
				(c as Node).queue_free()
	_clouds.clear()
	_on_cloud = null


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 TbFx 函数）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not TbFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			TbFx.burst(pos, aw, 1.2, 8, 0.1)
			TbFx.cloud_wave(pos, 2.6, aw, 0.5)
		FX_END:
			TbFx.burst(pos, false, 1.0, 6, 0.2)
		FX_STEP:
			var secs := floorf(v / 100.0)
			var r := fmod(v, 100.0)
			TbCloud.spawn(pos, maxf(r, 0.3), maxf(secs, 0.5), aw, false)
			TbFx.step_fx(pos + Vector3.UP * 0.08, aw)
		FX_KICK:
			TbFx.kick_fx(pos, pos + dir, aw)
			if v >= 0.5:
				TbFx.head_pop(pos + dir + Vector3.UP * 1.1, aw)
		FX_STOMP:
			var big := v >= 100.0
			var rr := maxf(fmod(v, 100.0), 0.5)
			if pos.y - TbFx.floor_at(pos.x, pos.z) < 1.0:
				TbFx.impact_big(pos, rr, aw, (1.6 if aw else 1.0) if big else 0.75)
			else:
				TbFx.stomp_fx(pos, rr, aw, big)
			TbFx.linger_ring(pos, rr * 1.2, aw, 1.2)
		FX_STAIR:
			var n := clampi(int(fmod(v, 100.0)), 1, 8)
			var secs2 := maxf(floorf(v / 100.0), 0.5)
			for k in n:
				TbCloud.spawn(pos + dir * float(k), CLOUD_R, secs2, false, false)
		FX_LEAP:
			var g := pos + dir
			TbFx.warn_ring(Vector3(g.x, TbFx.floor_at(g.x, g.z), g.z), AR_R if aw else R_R, maxf(v, 0.2), aw)
			TbFx.burst(pos, aw, 1.4, 8, -0.2)
			TbFx.cloud_wave(pos, 3.0, aw, 0.4)
		FX_SEA:
			TbFx.sea(pos, maxf(fmod(v, 100.0), 1.0), maxf(floorf(v / 100.0), 0.5), true)
		FX_MOON:
			TbFx.moon(pos, dir, 4.5, true, maxf(v, 0.3))
		FX_PILLAR:
			TbFx.pillar(pos, maxf(fmod(v, 100.0), 1.0), aw)


## 预热：云材质两套配色 + 各个网格（tb_cloud.gdshader + 描边）
static func warm_nodes() -> Array:
	return TbFx.warm_nodes()
