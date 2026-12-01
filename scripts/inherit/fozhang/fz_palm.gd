extends Node3D
## 金刚佛掌 E「大手印」（第二版，2026-11-30 晚；用户：「大招飞掌的效果也不好看，飞出去的时候一点压迫都没，多复用空间波动，场景范围特效等表现」）。
## 一只 5 米（蓄满 7.5 米）高的金刚巨掌，竖着平推出去：
##   蓄力（charging）：念珠飞进掌心，巨掌在人右后上方凭空撑开、随蓄力长大；掌后一圈圈立着的空间波动往外荡、脚下往里收的气；蓄满地面一圈裂纹 + 空间撕裂一下
##   推出（launch）：巨掌贴着地平推 length 米：前锋一道空气墙（立着的空间波动 + 墨青铜气浪弧 + 两侧风压针）、四角四道风压线拖在后面、
##                   两侧掀起尘浪、每 4.5 米一圈朝镜头的空间波动、屏幕扭曲跟着前锋；本机放的沿路犁一道沟（kit.trench，联机由 destruct 同步）
##   命中（pin）：第一个被打中的人贴在掌上往后滑一小段（0.22 秒），然后掌心卍印炸开（掌印 + 冲击 + 立着的大波动 + 碎块 + 地上一枚掌印 + 掌形坑；
##                蓄满再裂一道空间裂缝），巨掌碎成金光；剩下的路程只剩贴地往前推的余波（kit 的判定照旧扫到底，机制同第一版）
## 判伤害不在这儿（kit_fozhang._palms_tick 按 PALM_SPD 的时间表扫）；本节点只画（联机那边一样的节点，local = false：不犁沟、不炸坑）。
## 故意不写 class_name：用 preload 引用。

const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

const GROUP := "fz2_palm"
const H0 := 5.0                 # 点按的巨掌高
const H1 := 7.0                 # 蓄满
const HC0 := 3.0                # 蓄力时撑在身边那只（还没推出去）多高：点按 → 蓄满
const HC1 := 4.8
const WALL_GAP := 3.2           # 空气墙多远一道（手机档 ×1.8）
const RING_GAP := 4.5
const DUST_GAP := 2.6
const TRENCH_GAP := 5.0
const PIN_T := 0.22
const GROW := 0.25              # 飞出去越推越大（到头 ×1.25）：往远处飞的掌在屏幕上缩得没那么快（复审：22 米外只剩一个金点）
const GHOST_GAP := 2.0          # 掌影多远留一枚（手机档 ×1.5）
const GHOST_LIFE := 0.3
const SCAR_GAP := 0.9           # 掌底两角犁地留痕多远落一个点（GroundScar，手机档 ×1.5）
const GroundScar := preload("res://scripts/ground_scar.gd")

var d := Vector3.FORWARD
var w := 1.5                    # 判定半宽
var length := 22.0
var speed := 46.0
var aw := false
var k := 0.0                    # 蓄力档 0 … 1
var height := H0
var local := true
var kit: Node = null            # 本机：犁沟 / 炸坑走 kit.trench / blast
var anchor := Callable()        # 蓄力时撑在哪：() -> Transform3D（basis 不带缩放；origin = 巨掌下沿的地面点）
var small := false              # 千手的小掌（不犁沟、不放尘浪、空气墙少）

var _palm: Node3D = null
var _streaks: Array = []
var _state := 0                 # 0 蓄力 · 1 飞 · 2 贴着人推 · 3 散了（余波）· 4 收尾
var _t := 0.0
var _o := Vector3.ZERO
var _dist := 0.0
var _wall_at := 0.6
var _ring_at := 1.5
var _dust_at := 1.0
var _trench_from := Vector3.INF
var _trench_at := 0.0
var _pin_wr: WeakRef = null
var _pin_at := Vector3.ZERO
var _pin_t := 0.0
var _pulse_t := 0.0
var _full_cue := false
var _gy := 0.0
var _y0 := 0.0                  # 推出时掌心离地多高（巨掌下沿贴地）
var _off0 := Vector3.ZERO      # 推出那一刻巨掌离起飞线的偏移（蓄力时撑在右后上方）：0.12 秒里收回到线上
var _fade := 1.0
var _h_disp := HC0              # 蓄力时现在画多高
var _h_launch := H0             # 推出那一刻多高（0.12 秒里长到 height）
var _grow := 1.0                # 现在放大到几倍（GROW）
var _ghost_at := 1.2
var _scar_at := 0.4


func _ready() -> void:
	add_to_group(GROUP)
	_palm = FzFx.palm_node(height, aw)
	_palm.reparent(self)
	FzFx.palm_fade(_palm, 0.0, 0.6)
	for i in 4:
		var s := Vfx.persistent_sprite(FzFx.pal(aw)["hot"] if i < 2 else FzFx.pal(aw)["fx"], 2)
		s.visible = false
		_streaks.append(s)
	if _state == 0 and anchor.is_valid():
		_place_anchor(0.0)


func _exit_tree() -> void:
	for s: Variant in _streaks:
		if is_instance_valid(s):
			(s as Node).queue_free()
	_streaks.clear()


## 蓄力：k 0 → 1（kit 每帧给）
func set_charge(v: float) -> void:
	k = clampf(v, 0.0, 1.0)
	height = lerpf(H0, H1, k)
	if k >= 0.95 and not _full_cue:
		_full_cue = true
		var c := _palm.global_position if is_instance_valid(_palm) else global_position
		if not Vfx.lite:
			Vfx.space_crack(c + d * 1.5, FzFx.pal(aw)["fx"], 2.2, 4, 0.5, 0.35)
		var g := Vector3(c.x, FzFx.floor_at(c), c.z)
		if c.y - g.y < 9.0:
			Vfx.ground_break(g, 0.9, 0.9)
			QiFx.wave(g + Vector3.UP * 0.2, 5.0, FzFx.pal(aw)["fx"], 0.4, false, 0.06)
		FzFx.palm_pulse(_palm, 0.9, 0.35)


## 推出去（o = 判定的起点，d0 = 方向；蓄力时没有 anchor 的直接从 o 起飞）
func launch(o: Vector3, d0: Vector3) -> void:
	d = Vector3(d0.x, 0.0, d0.z).normalized() if Vector3(d0.x, 0.0, d0.z).length_squared() > 1e-4 else d0.normalized()
	_o = o
	_gy = FzFx.floor_at(o)
	# 巨掌下沿贴地：掌心中心离地约 0.42 个掌高；人在高处（离地 > 6 米）就在人的高度推
	_y0 = _gy + height * 0.42 if o.y - _gy < 6.0 else o.y
	_off0 = (global_position - Vector3(o.x, _y0, o.z)) if _state == 0 else Vector3.ZERO
	_h_launch = _h_disp if _state == 0 else height
	_state = 1
	_t = 0.0
	_dist = 0.0
	_trench_from = Vector3(o.x, _gy + 0.3, o.z)
	_grow = 1.0
	_ghost_at = 1.2
	_scar_at = 0.4
	if not small:
		for sc: Variant in _scars():
			(sc as Node).call("cut")
	FzFx.palm_pulse(_palm, 0.45, 0.3)
	FzFx.palm_fade(_palm, 1.0, 1.0)
	var p := FzFx.pal(aw)
	# 出手那一下：掌后一大圈立着的波动 + 往前一圈气浪 + 冲击
	CgFx.ring_warp(o + d * 1.2, d, height * 0.55, p["fx"], 0.45, 0.08)
	FzFx.tear(o + d * 2.0, d, height * 0.35, height * 0.9, 0.42, aw)
	Vfx.shockwave(o + d * 1.5, d, p["hot"], 1.4 + k)
	if not small and o.y - _gy < 6.0:
		FzFx.dust_wave(Vector3(o.x, _gy, o.z), -d, 8, 5.0, 1.2)


## kit 报：第一个被打中的人（贴在掌上推一小段再炸）
func pin(t: Node3D) -> void:
	if _state != 1:
		return
	_pin_wr = weakref(t) if t != null else null
	_pin_at = global_position
	_pin_t = 0.0
	_state = 2


## 联机：知道打中的位置（没有那个人）
func pin_at(pos: Vector3) -> void:
	if _state != 1:
		return
	_pin_wr = null
	_pin_at = pos
	_pin_t = 0.0
	_state = 2


## 蓄力被打断（没推出去）：散掉
func cancel() -> void:
	if _state != 0:
		return
	_state = 4
	_t = 0.0


func _place_anchor(dt: float) -> void:
	var xf: Variant = anchor.call()
	if not (xf is Transform3D):
		return
	var t := xf as Transform3D
	d = -(t.basis.y)
	var h := lerpf(HC0, HC1, k) * (0.35 + 0.65 * minf(_t / 0.22, 1.0))      # 起手 0.22 秒从小撑开，随蓄力长大
	_h_disp = h
	var c := t.origin + Vector3.UP * h * 0.46
	FzFx.palm_place(_palm, c, t.basis, h)
	global_position = c
	# 掌后一圈圈空间波动往外荡、脚下往里收的气
	_pulse_t -= dt
	if _pulse_t <= 0.0 and dt > 0.0:
		_pulse_t = 0.2 if not Vfx.lite else 0.34
		var p := FzFx.pal(aw)
		CgFx.ring_warp(c - d * 0.6, d, h * (0.4 + 0.25 * k), p["fx"], 0.4, 0.05 + 0.03 * k)
		FzFx.palm_fade(_palm, minf(_t / 0.15, 1.0), 0.3 + 0.7 * k)


func _process(dt: float) -> void:
	_t += dt
	match _state:
		0:
			_place_anchor(dt)
			FzFx.palm_fade(_palm, minf(_t / 0.15, 1.0))
		1:
			_fly(dt)
		2:
			_carry(dt)
		3:
			_after(dt)
		_:
			_fade = maxf(_fade - dt / 0.2, 0.0)
			FzFx.palm_fade(_palm, _fade)
			if _fade <= 0.0:
				queue_free()


func _front() -> Vector3:
	return global_position + d * height * 0.06


func _fly(dt: float) -> void:
	var step := speed * dt
	_dist = minf(_dist + step, length)
	_grow = 1.0 + GROW * (_dist / maxf(length, 1.0)) * (0.4 if small else 1.0)
	var hh := lerpf(_h_launch, height, minf(_t / 0.12, 1.0)) * _grow
	var c := _o + d * _dist
	c.y = _y0 - (height - hh) * 0.42
	var u := maxf(0.0, 1.0 - _t / 0.12)
	c += _off0 * u * u
	global_position = c
	FzFx.palm_place(_palm, c, FzFx.push_basis(d), hh)
	_trail(c)
	_path_fx(c)
	_ghosts(c, hh)
	_scrape(c, hh)
	if _dist >= length:
		_end_fly()


## 四角四道风压线：掌的上下左右沿去向往后拖（白芯两道、金两道），最长 7 米
func _trail(c: Vector3) -> void:
	var side := d.cross(Vector3.UP).normalized()
	var tl := minf(_dist, 7.0)
	if tl < 0.8:
		return
	var hz := height * _grow
	var hw := hz * 0.36
	var corners := [c + side * hw + Vector3.UP * hz * 0.3, c - side * hw + Vector3.UP * hz * 0.3,
		c + side * hw * 1.1 - Vector3.UP * hz * 0.25, c - side * hw * 1.1 - Vector3.UP * hz * 0.25]
	for i in 4:
		var s: MeshInstance3D = _streaks[i]
		if not is_instance_valid(s):
			continue
		Vfx.place_streak(s, (corners[i] as Vector3) - d * (tl * 0.5 + 0.5), d, tl * 1.2, 0.16 if i < 2 else 0.3)
		s.visible = true


func _hide_streaks() -> void:
	for s: Variant in _streaks:
		if is_instance_valid(s):
			(s as MeshInstance3D).visible = false


## 一路上：空气墙 / 空间波动 / 尘浪 / 犁沟 / 屏幕扭曲
func _path_fx(c: Vector3) -> void:
	var p := FzFx.pal(aw)
	var near_g := c.y - _gy < height * 0.7
	if _dist >= _wall_at:
		_wall_at += WALL_GAP * (1.8 if Vfx.lite else 1.0) * (1.6 if small else 1.0)
		if FzFx.cam_d(c) > 3.0:
			FzFx.air_wall(_front(), d, height * (0.42 if not small else 0.32), aw, k > 0.95 or aw)
	if _dist >= _ring_at:
		_ring_at += RING_GAP * (2.0 if Vfx.lite else 1.0)
		if not small:
			# 复审：原来是朝镜头的 space_ring —— 往前推时一圈圈套在人身上像靶心。改成贴地平躺的震波（平躺 = 地在抖），贴地时才放
			if near_g:
				QiFx.wave(Vector3(c.x, _gy + 0.15, c.z), height * _grow * 0.75, p["fx"], 0.45, false, 0.06 + 0.02 * k)
			else:
				Vfx.space_ring(c - d * 0.8, height * 0.4, p["fx"], 0.4, 0.05 + 0.02 * k)
	if near_g and not small and _dist >= _dust_at:
		_dust_at += DUST_GAP * (1.7 if Vfx.lite else 1.0)
		var side := d.cross(Vector3.UP).normalized()
		var g := Vector3(c.x, _gy, c.z) - d * 1.0
		FzFx.dust_wave(g + side * height * 0.38, side, 5, 5.5 + 3.0 * k, 1.1 + 0.4 * k)
		FzFx.dust_wave(g - side * height * 0.38, -side, 5, 5.5 + 3.0 * k, 1.1 + 0.4 * k)
	if local and near_g and not small and is_instance_valid(kit) and _dist >= _trench_at + TRENCH_GAP:
		var to := Vector3(c.x, _gy + 0.3, c.z)
		if _trench_from != Vector3.INF:
			kit.call("trench", _trench_from, to, w * 1.7, 0.55 + 0.45 * k)
		_trench_from = to
		_trench_at = _dist
	FzFx.warp(_front(), 0.016 + 0.008 * k if not small else 0.01)


## 掌影：一路每 GHOST_GAP 米留一枚发光的掌形剪影（掌印那张方片，朝去向），GHOST_LIFE 秒里胀一点、淡掉。
## 掌往远处飞时，身后一串掌影由近到远排成一条「掌的隧道」——从人到掌整段都有东西，不再是空地上一个越来越小的点
func _ghosts(c: Vector3, hh: float) -> void:
	if _dist < _ghost_at or not FzFx.ok() or Vfx.root.has_meta("fz_noghost"):      # fz_noghost：走查量帧耗时的对照开关（fz_walk._efly）
		return
	_ghost_at = _dist + GHOST_GAP * (1.5 if Vfx.lite else 1.0) * (1.7 if small else 1.0)
	var p := FzFx.pal(aw)
	var pr := MeshInstance3D.new()
	pr.mesh = FzFx.quad()
	var pm := FzFx.print_mat(aw, 0.0)
	pm.set_shader_parameter("glow", 0.55)        # 复审：0.85 在白地上发白发虚 —— 压低辉光、加实底，掌影是「暖金实影 + 墨边」
	pm.set_shader_parameter("fill", 0.62 if not small else 0.4)
	pm.set_shader_parameter("halo", 0.3)
	pr.material_override = pm
	pr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(pr)
	var bs := FzFx.push_basis(d)
	var q := Basis(bs.x, bs.z, -bs.y)      # 方片：上 = 指尖、朝 d（同 burst_fx）
	var s0 := hh / FzFx.PALM_LEN * FzFx.MASK_EXT * 2.0
	var at := c - d * 0.4
	pr.global_transform = Transform3D(q.scaled(Vector3.ONE * s0 * 0.98), at)
	var a0 := 0.72 if not small else 0.5
	var tw := pr.create_tween()
	tw.set_parallel(true)
	tw.tween_property(pr, "global_transform", Transform3D(q.scaled(Vector3.ONE * s0 * 1.14), at - d * 0.6), GHOST_LIFE).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: pm.set_shader_parameter("alpha", v), a0, 0.0, GHOST_LIFE).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(pr.queue_free)
	if not small and not Vfx.lite:
		Vfx.glint(at + Vector3(randf_range(-1, 1), randf_range(-0.6, 1.0), randf_range(-1, 1)) * hh * 0.3, p["hot"], 0.8)


## 掌底两角贴着地犁过去：两道平行的地裂 + 两侧翻起的碎石（GroundScar，同遁光贴地飞那套；纯画面，联机两边各画各的）
func _scrape(c: Vector3, hh: float) -> void:
	if small or _dist < _scar_at or Vfx.root.has_meta("fz_noghost"):
		return
	_scar_at = _dist + SCAR_GAP * (1.5 if Vfx.lite else 1.0)
	if c.y - _gy > hh * 0.7 or not FzFx.ok():
		return
	var side := d.cross(Vector3.UP).normalized()
	var g := Vector3(c.x, _gy, c.z) - d * 0.3
	var sc := _scars()
	var hw := hh * 0.3
	(sc[0] as Node).call("add", g + side * hw, d, 0.75 + 0.25 * k)
	(sc[1] as Node).call("add", g - side * hw, d, 0.75 + 0.25 * k)


## 两条共用的地痕（挂 Vfx.root 的 meta，别每掌新建：GroundScar 自己是 MultiMesh 环形缓冲）
static func _scars() -> Array:
	var out: Array = []
	for key: String in ["fz_scar_l", "fz_scar_r"]:
		var n: Variant = Vfx.root.get_meta(key) if Vfx.root.has_meta(key) else null
		if not is_instance_valid(n):
			var sc: Node = GroundScar.new()
			sc.set("lite", Vfx.lite)
			Vfx.root.add_child(sc)
			Vfx.root.set_meta(key, sc)
			n = sc
		out.append(n)
	return out


## 贴着人往后推一小段
func _carry(dt: float) -> void:
	_pin_t += dt
	var t: Variant = _pin_wr.get_ref() if _pin_wr != null else null
	var at := _pin_at + d * _pin_t * 12.0
	if t != null and is_instance_valid(t) and (t as Node3D).is_inside_tree():
		var tn := t as Node3D
		at = Proj.aim_of(tn) - d * 0.9
	var c := Vector3(at.x, maxf(_y0 - height * 0.15, at.y), at.z)
	global_position = c
	FzFx.palm_place(_palm, c, FzFx.push_basis(d), height * _grow * (1.0 + 0.1 * _pin_t / PIN_T))
	_trail(c)
	FzFx.warp(_front(), 0.022)
	if _pin_t >= PIN_T:
		_burst(at + d * 0.9)


## 掌心卍印炸开
func _burst(at: Vector3) -> void:
	_state = 3
	_t = 0.0
	_hide_streaks()
	var p := FzFx.pal(aw)
	var big := k > 0.95 or aw
	burst_fx(at, d, height, aw, big)
	# 地上一枚掌形坑（本机挖；联机 destruct 同步）
	var g := Vector3(at.x, FzFx.floor_at(at), at.z)
	if at.y - g.y < 4.5 and not small:
		FzFx.ground_print(g + d * 1.0, d, w * 2.4, aw, 1.1)
		if local and is_instance_valid(kit):
			kit.call("blast", g + Vector3.UP * 0.3, 2.0 + 1.0 * k, 0.8 + 0.5 * k, d)
		FzFx.crater_fx(g, 2.0 + 1.0 * k, aw, big)
	Sfx.play("fist_boom", -1.0, 0.7 - 0.1 * k)
	# 巨掌碎成金光：再往前胀一点、淡掉
	var tw := _palm.create_tween()
	tw.tween_method(func(v: float) -> void: FzFx.palm_fade(_palm, v, 1.0 - v), 1.0, 0.0, 0.24)
	tw.parallel().tween_property(_palm, "scale", _palm.scale * 1.15, 0.24)
	_dist = _o.distance_to(at)


## 炸开的那一下（本机 / 联机共用）：掌印按下去涨开 + 立着的大波动 + 冲击环 + 针 + 碎块；big 再裂空间裂缝
static func burst_fx(at: Vector3, d: Vector3, height: float, aw: bool, big: bool) -> void:
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	var pr := MeshInstance3D.new()
	pr.mesh = FzFx.quad()
	var pm := FzFx.print_mat(aw, 1.0)
	pm.set_shader_parameter("glow", 1.0)
	pm.set_shader_parameter("fill", 0.7)
	pr.material_override = pm
	pr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(pr)
	var bs := FzFx.push_basis(d)
	var q := Basis(bs.x, bs.z, -bs.y)      # 方片：上 = 指尖（巨掌的 +Z）、朝 d
	var s0 := height / FzFx.PALM_LEN * FzFx.MASK_EXT * 2.0
	pr.global_transform = Transform3D(q.scaled(Vector3.ONE * s0 * 0.85), at - d * 0.3)
	var tw := pr.create_tween()
	tw.set_parallel(true)
	tw.tween_property(pr, "global_transform", Transform3D(q.scaled(Vector3.ONE * s0 * 1.35), at + d * 0.6), 0.32).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: pm.set_shader_parameter("alpha", v), 1.0, 0.0, 0.32).set_delay(0.05)
	tw.chain().tween_callback(pr.queue_free)
	CgFx.ring_warp(at, d, height * 0.75, p["fx"], 0.5, 0.1 if big else 0.08)
	FzFx.tear(at + d * 0.5, d, height * 0.4, height * 1.1, 0.5, aw)
	Vfx.shockwave(at, d, p["hot"], 1.8 + (0.8 if big else 0.0))
	Vfx.space_ring(at, height * 0.45, p["fx"], 0.4, 0.07)
	CgFx.needles(at, d, 0, p["fx"], aw, height * 0.9, 0.4, 0.12, 22)
	Vfx.debris(at, d + Vector3.UP * 0.5, [p["hi"], p["lo"], p["glow"]], 8 if Vfx.lite else 14, 8.0, 1.2)
	Vfx.flash_light(at, p["fx"], 2.2, 9.0, 0.25)
	if big and not Vfx.lite:
		Vfx.space_crack(at, p["fx"], 2.6, 5, 0.5, 0.4)


## 炸开以后：剩下的路程只有贴地往前推的余波（空间波动 + 尘浪），判定照旧扫到底
func _after(dt: float) -> void:
	if _dist >= length:
		queue_free()
		return
	_dist = minf(_dist + speed * dt, length)
	var c := _o + d * _dist
	c.y = _y0
	global_position = c
	if _dist >= _ring_at:
		_ring_at = _dist + RING_GAP * (2.0 if Vfx.lite else 1.4)
		CgFx.ring_warp(c - Vector3.UP * height * 0.2, d, height * 0.35, FzFx.pal(aw)["fx"], 0.35, 0.04)
	if not small and c.y - _gy < height * 0.7 and _dist >= _dust_at:
		_dust_at = _dist + DUST_GAP * 2.0
		FzFx.dust_wave(Vector3(c.x, _gy, c.z), d, 4, 5.0, 1.0)


## 飞到头没打中：巨掌顶出去最后一截、碎成金光
func _end_fly() -> void:
	_state = 4
	_t = 0.0
	_hide_streaks()
	var p := FzFx.pal(aw)
	var c := global_position
	CgFx.ring_warp(c + d * 1.0, d, height * 0.5, p["fx"], 0.4, 0.06)
	CgFx.needles(c, d, 3, p["fx"], aw, height * 0.6, 0.35, 0.09, 14)
	for i in (3 if Vfx.lite else 6):
		Vfx.glint(c + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * height * 0.3, p["hot"], 1.0)
	if local and is_instance_valid(kit) and c.y - _gy < height * 0.7 and not small:
		var to := Vector3(c.x, _gy + 0.3, c.z)
		if _trench_from != Vector3.INF and _trench_from.distance_to(to) > 1.0:
			kit.call("trench", _trench_from, to, w * 1.7, 0.55 + 0.45 * k)


func state() -> int:
	return _state


## 联机来的「打中了」：找离 pos 最近的那只还在飞的远端巨掌
static func remote_pin(tree: SceneTree, pos: Vector3, d0: Vector3) -> bool:
	var best: Node3D = null
	var bd := 12.0
	for n: Node in tree.get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or bool(n.get("local")) or int(n.call("state")) != 1:
			continue
		var dd := (n as Node3D).global_position.distance_to(pos)
		if dd < bd:
			bd = dd
			best = n as Node3D
	if best != null:
		best.call("pin_at", pos)
		return true
	return false
