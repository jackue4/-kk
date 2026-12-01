extends Node3D
## 金刚佛掌第二版的常驻外形（2026-11-30 晚；用户：「普通状态下，都看不出来用了传承，化龙的表现形式就很好，玩家身上长了小龙角」）。
## 挂在 VoxelHero 下（名 FzBody），本机主角（kit_fozhang.on_fruit_begin）和联机木偶（fozhang_look.attach_half）同一套：
##   · 金刚臂铠：双前臂一副青铜护臂（两道发光的经文金箍 + 肘后护鳍）、双手一副金刚拳套（四颗发光的金指节 + 腕箍 + 手背金甲）——
##     比手臂粗一圈（手机 6 米外读得出），dragon_half 着色器 + 墨线（化龙的龙爪同一套做法，只换配色）
##   · 拳头上一圈暖金的火光（fozhang_fx 火光，公告板，很小）
##   · 绕身念珠：16 颗（手机 12）青铜念珠在胸口斜着绕圈慢转（化龙小龙魂的位置），腰上一圈亮；参与出招：
##       beads_to(fn)  飞进掌心（E）· beads_mode("shield") 护身圈（Q）· beads_mode("hide") 收起（Z 串成金刚臂 / R 化作法相的项链）· beads_mode("orbit") 回来
##   · 步步生莲：走 / 跑时每一步脚下开一朵小莲花（MultiMesh 一次画完，最多 10 朵，1.1 秒淡掉）；站定时脚下一圈若隐若现的莲台光
##   · 额间一枚朱砂卍；身上一圈淡青铜描边（VoxelHero.set_outline，觉醒描边在的时候让给它）
## 觉醒：set_aw(true) → 臂铠赤金、念珠火色、莲花赤金。
## 2026-12-01 第三版复审（用户：「不要实体建模，实体模型都太丑了，包括玩家使用传承时候手部的装饰都要改」）：
##   方块臂铠 / 拳套不再挂；用户又补一句「手部我不要手掌，可以是几个光环即可，不要这么复杂」→ 每条前臂套两圈发光的细环（腕上一圈、小臂一圈，
##   慢慢转、呼吸，出掌 / 反震时鼓亮变大），拳上火光也不画了。
## 只管画；释放时自己把描边还回去。故意不写 class_name：用 preload 引用。

const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "FzBody"
const PART_K := 1.5            # 臂铠 / 拳套比写实的大多少（手机 6 米外要读得出）
const BEAD_N := 16
const BEAD_N_LITE := 12
const BEAD_R := 0.92           # 念珠圈半径（米）
const BEAD_SIZE := 0.2
const BEAD_SPIN := 1.1         # 绕圈角速度（弧度 / 秒）
const LOTUS_N := 10
const LOTUS_LIFE := 1.1
const LOTUS_SIZE := 0.78
const OUTLINE_K := 0.55

var hero: Node3D = null
var aw := false
var _mat: ShaderMaterial = null        # 臂铠
var _mat_mark: ShaderMaterial = null   # 朱砂
var _mat_bead: ShaderMaterial = null
var _parts: Array = []
var _beads: MultiMeshInstance3D = null
var _bn := BEAD_N
var _bp: PackedVector3Array = PackedVector3Array()     # 每颗念珠现在在哪（世界）
var _bsz: PackedFloat32Array = PackedFloat32Array()     # 每颗多大
var _mode := "orbit"
var _mode_fn := Callable()             # beads_to 的目标（() -> Vector3）
var _lotus: MultiMeshInstance3D = null
var _lot: Array = []                   # [位置, 年龄, 转角, 大小]
var _lot_i := 0
var _pad: MeshInstance3D = null        # 站定时脚下的莲台光
var _pad_mat: ShaderMaterial = null
var _pad_k := 0.0
var _fists: Array = []                 # 两只拳头上的火光
var _fist_mat: ShaderMaterial = null
var _sigils: Array = []                # 第三版复审：前臂上的光环（4 圈）
var _ring_mat: StandardMaterial3D = null
var _sig_flare := 0.0
var _sig_fade := 1.0
var _t := 0.0
var _step_t := 0.0
var _side := 1.0
var _last := Vector3.INF
var _spd := 0.0
var _born := 0.0                       # 长出来的进度（念珠从胸口散开）
var _dying := false
var _line_set := -1.0                  # 上一次设的描边强度（-1 = 没设过）
var _line_col := Color(0.62, 0.38, 0.16)
var _owner_wr: WeakRef = null          # 谁在驱动这身外形（有 _awake_fx 的那个：本机 air_melee / 联机 remote_player）


## 挂上（已经挂着就只换配色、返回原来那个）
static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/fozhang/fz_body.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _ready() -> void:
	_mat = FzFx.half_mat(aw, "armor")
	_mat_mark = FzFx.half_mat(aw, "mark", 0.008)
	_mat_bead = FzFx.half_mat(aw, "bead", 0.012)
	_build_parts()
	_build_beads()
	_build_lotus()
	_build_fists()
	_pulse(1.4, 0.6)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for n: Variant in [_beads, _lotus, _pad] + _fists + _sigils:
		if is_instance_valid(n):
			(n as Node).queue_free()


# ---------- 臂铠 / 拳套 / 朱砂 ----------

func _build_parts() -> void:
	var meshes := _meshes()
	var slots := [["head", "mark", _mat_mark]]      # 第三版复审：臂铠 / 拳套（方块件）不挂了，手上换成虚化掌印（_build_fists）
	var i := 0
	for sl: Array in slots:
		var joint := hero.get(str(sl[0])) as Node3D
		var mesh: Mesh = meshes.get(str(sl[1]), null)
		if joint == null or mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Fz_" + str(sl[1])
		mi.mesh = mesh
		mi.material_override = sl[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		joint.add_child(mi)
		_parts.append(mi)
		mi.scale = Vector3.ONE * 0.05
		var tw := mi.create_tween()
		tw.tween_interval(0.05 * float(i))
		tw.tween_property(mi, "scale", Vector3.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		i += 1


## 按体型量挂点（同 dragon_body._metrics），网格按体型缓存在 Vfx.root 的 meta 上
func _meshes() -> Dictionary:
	var m: Dictionary = DragonBody._metrics(hero)
	var ck := "fz2_body_" + str(m["key"])
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(ck):
		return Vfx.root.get_meta(ck)
	var out := build_meshes(m)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(ck, out)
	return out


## 关节本地系：手臂 / 手顺着 -Y 往下长；手背 = +Z；前 = -Z
static func build_meshes(m: Dictionary) -> Dictionary:
	var out := {}
	var hb: AABB = m["head"]
	var ub: AABB = m["upper"]
	var hl: float = m["hand"]
	var K := PART_K * clampf(ub.size.x / 0.48, 0.85, 1.3)
	for side: String in ["r", "l"]:
		var sx := 1.0 if side == "r" else -1.0
		# ---- 护臂：从肘到腕一截方筒（比胳膊粗一圈）+ 两道发光的经文金箍 + 肘后往外翘的护鳍 ----
		var st := FzFx._st()
		var L := 0.2 * K
		FzFx._box(st, Vector3(0, 0.0, 0), Vector3(0, -L, 0), 0.17 * K, 0.17 * K, Vector3(0, 0, 1), Vector2(0.22, 0.5), Vector2(0.0, 0.08), 0.0, 1.12)
		FzFx._box(st, Vector3(0, -L * 0.22, 0), Vector3(0, -L * 0.36, 0), 0.2 * K, 0.2 * K, Vector3(0, 0, 1), Vector2(0.85, 0.85), Vector2(1.0, 1.0), 1.0)
		FzFx._box(st, Vector3(0, -L * 0.78, 0), Vector3(0, -L * 0.94, 0), 0.21 * K, 0.21 * K, Vector3(0, 0, 1), Vector2(0.85, 0.85), Vector2(1.0, 1.0), 1.0)
		var e0 := Vector3(sx * 0.06 * K, -0.01, 0.04 * K)
		DragonBody._prism(st, e0, e0 + Vector3(sx * 0.09, 0.07, 0.11) * K, 0.1 * K, 0.008, 0.03 * K, 0.006, Vector3(sx, 0, 0), Vector2(0.4, 0.9), Vector2(0.05, 0.95), 0.0)
		DragonBody._prism(st, e0 - Vector3(0, 0.06, 0) * K, e0 + Vector3(sx * 0.07, 0.0, 0.1) * K, 0.08 * K, 0.006, 0.025 * K, 0.005, Vector3(sx, 0, 0), Vector2(0.4, 0.9), Vector2(0.05, 0.9), 0.0)
		out["fore_" + side] = st.commit()
		# ---- 拳套：手整个包一层（拳面朝前）+ 腕箍 + 四颗发光的金指节 + 手背一块金甲 ----
		st = FzFx._st()
		var hd := maxf(hl, 0.08) * 1.15
		FzFx._box(st, Vector3(0, 0.02, 0), Vector3(0, -hd, 0), 0.15 * K, 0.13 * K, Vector3(0, 0, 1), Vector2(0.3, 0.6), Vector2(0.0, 0.15), 0.0)
		FzFx._box(st, Vector3(0, 0.035, 0), Vector3(0, -0.012, 0), 0.19 * K, 0.17 * K, Vector3(0, 0, 1), Vector2(0.85, 0.85), Vector2(1.0, 1.0), 1.0)
		for j in 4:
			var x := (float(j) - 1.5) * 0.034 * K
			var ky := -hd * 0.78
			FzFx._box(st, Vector3(x, ky, 0.052 * K), Vector3(x, ky, 0.088 * K), 0.03 * K, 0.034 * K, Vector3(0, 1, 0), Vector2(0.9, 0.95), Vector2(1.0, 1.0), 1.0)
		FzFx._box(st, Vector3(0, -hd * 0.15, 0.06 * K), Vector3(0, -hd * 0.62, 0.068 * K), 0.1 * K, 0.014 * K, Vector3(0, 0, 1), Vector2(0.75, 0.8), Vector2(0.3, 0.5), 1.0)
		out["hand_" + side] = st.commit()
	# ---- 额间朱砂卍（头的前面，眉心偏上）----
	var stm := FzFx._st()
	var c := Vector3(0.0, hb.position.y + hb.size.y * 0.66, hb.position.z - 0.012)
	var s := 0.032 * clampf(hb.size.x / 0.6, 0.8, 1.3)
	var nz := Vector3(0, 0, -1)
	var seg := [[Vector3(0, -1, 0), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(1, 0, 0)],
		[Vector3(0, 1, 0), Vector3(-0.7, 1, 0)], [Vector3(-1, 0, 0), Vector3(-1, -0.7, 0)],
		[Vector3(0, -1, 0), Vector3(0.7, -1, 0)], [Vector3(1, 0, 0), Vector3(1, 0.7, 0)]]
	for sg: Array in seg:
		DragonBody._prism(stm, c + (sg[0] as Vector3) * s, c + (sg[1] as Vector3) * s, s * 0.42, s * 0.42, 0.012, 0.012, nz, Vector2(0.9, 0.9), Vector2(1.0, 1.0), 1.0)
	out["mark"] = stm.commit()
	return out


# ---------- 念珠 ----------

func _build_beads() -> void:
	_bn = BEAD_N_LITE if Vfx.lite else BEAD_N
	_beads = MultiMeshInstance3D.new()
	_beads.name = "FzBeads"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = FzFx.bead_mesh()
	mm.instance_count = _bn
	_beads.multimesh = mm
	_beads.material_override = _mat_bead
	_beads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beads.extra_cull_margin = 4.0
	add_child(_beads)
	_beads.top_level = true
	_beads.global_transform = Transform3D.IDENTITY
	var c := _chest()
	_bp.resize(_bn)
	_bsz.resize(_bn)
	for i in _bn:
		_bp[i] = c
		_bsz[i] = 0.0


## 胸口（念珠圈的圆心）
func _chest() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var up := hero.get("upper") as Node3D
	var hy := hero.global_basis.y.length()
	if up != null:
		return up.global_position + Vector3.UP * 0.26 * hy
	return hero.global_position + Vector3.UP * 1.05 * hy


func _fwd() -> Vector3:
	return FzFx.facing_of(hero)


## 念珠飞去 fn() 那一点（E：飞进掌心）；fn 无效 = 回到绕圈
func beads_to(fn: Callable) -> void:
	_mode_fn = fn
	_mode = "to" if fn.is_valid() else "orbit"


## orbit 绕圈 · shield 护身圈（大、快、平）· hide 收起 · burst 往外一炸再回来
func beads_mode(m: String) -> void:
	_mode = m
	if m == "burst":
		for i in _bn:
			var a := TAU * float(i) / float(_bn)
			_bp[i] = _bp[i] + Vector3(cos(a), 0.3, sin(a)) * 1.2
		_mode = "orbit"


func bead_mode() -> String:
	return _mode


## 念珠现在的位置（金刚臂 / 法相项链从这儿接过去）
func bead_points() -> PackedVector3Array:
	return _bp


func _tick_beads(dt: float) -> void:
	var c := _chest()
	var f := _fwd()
	var right := f.cross(Vector3.UP).normalized()
	var hy := hero.global_basis.y.length() if is_instance_valid(hero) else 1.0
	# 圈面：后面（镜头那一侧）压低、往右歪一点 —— 从身后的镜头看是一个开口的椭圆，不是一条线
	var b := Basis(right, 0.38) * Basis(f, 0.22)
	var r := BEAD_R * hy
	var spin := BEAD_SPIN
	var sz := BEAD_SIZE * hy
	var rate := 9.0
	match _mode:
		"shield":
			b = Basis.IDENTITY
			r = 1.55 * hy
			spin = 5.5
			sz *= 1.45
			rate = 14.0
		"hide":
			sz = 0.0
			rate = 12.0
		"to":
			rate = 16.0
	var mm := _beads.multimesh
	for i in _bn:
		var a := _t * spin + TAU * float(i) / float(_bn)
		var want := c + b * Vector3(cos(a), 0.0, sin(a)) * r + Vector3.UP * 0.05 * sin(_t * 2.6 + float(i))
		var s := sz * (1.3 if i % 4 == 0 else 1.0)
		if _mode == "to" and _mode_fn.is_valid():
			var hp: Variant = _mode_fn.call()
			if hp is Vector3:
				var aa := _t * 9.0 + TAU * float(i) / float(_bn)
				want = (hp as Vector3) + Vector3(cos(aa), sin(aa * 0.7), sin(aa)) * 0.22 * hy
				s *= 0.75
		var k := 1.0 - exp(-dt * rate * (1.0 + 0.04 * float(i)))
		if _born < 1.0:
			k *= _born
		_bp[i] = _bp[i].lerp(want, k)
		_bsz[i] = lerpf(_bsz[i], s * (0.0 if _dying else 1.0), 1.0 - exp(-dt * 10.0))
		var tg := Vector3(-sin(a), 0.0, cos(a))
		var bb := Basis.looking_at(b * tg, Vector3.UP) if (b * tg).length_squared() > 1e-4 else Basis.IDENTITY
		mm.set_instance_transform(i, Transform3D((bb * Basis(Vector3.RIGHT, PI * 0.5)).scaled(Vector3.ONE * maxf(_bsz[i], 0.001)), _bp[i]))


# ---------- 步步生莲 ----------

func _build_lotus() -> void:
	_lotus = MultiMeshInstance3D.new()
	_lotus.name = "FzLotus"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = FzFx.plane()
	mm.instance_count = LOTUS_N
	_lotus.multimesh = mm
	var lm := FzFx.fx_mat(0, aw, 0.95)
	lm.set_shader_parameter("inst", true)
	lm.set_shader_parameter("fill", 0.4)
	lm.render_priority = -2
	_lotus.material_override = lm
	_lotus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lotus.extra_cull_margin = 30.0
	add_child(_lotus)
	_lotus.top_level = true
	_lotus.global_transform = Transform3D.IDENTITY
	for i in LOTUS_N:
		_lot.append([Vector3.ZERO, 99.0, 0.0, 1.0])
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3.ZERO))
		mm.set_instance_color(i, Color(1, 1, 1, 0))
	_pad_mat = FzFx.fx_mat(0, aw, 0.0)
	_pad_mat.set_shader_parameter("fill", 0.22)
	_pad_mat.render_priority = -3
	_pad = MeshInstance3D.new()
	_pad.name = "FzPad"
	_pad.mesh = FzFx.plane()
	_pad.material_override = _pad_mat
	_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pad)
	_pad.top_level = true


func _tick_lotus(dt: float) -> void:
	var p := hero.global_position
	var g := FzFx.floor_at(p)
	var h := p.y - g
	if _last != Vector3.INF and dt > 0.0:
		var v := Vector3(p.x - _last.x, 0.0, p.z - _last.z).length() / dt
		_spd = lerpf(_spd, minf(v, 40.0), 1.0 - exp(-dt * 8.0))
	_last = p
	# 走 / 跑 / 贴地飞：每一步开一朵
	_step_t -= dt
	if not _dying and h < 1.0 and _spd > 1.6 and _spd < 30.0 and _step_t <= 0.0:
		_step_t = clampf(1.2 / _spd, 0.16, 0.42)
		_side = -_side
		var f := _fwd()
		var right := f.cross(Vector3.UP).normalized()
		var at := Vector3(p.x, g, p.z) + right * 0.2 * _side + f * 0.15
		_lot[_lot_i] = [at, 0.0, randf() * TAU, randf_range(0.85, 1.1)]
		_lot_i = (_lot_i + 1) % LOTUS_N
	var mm := _lotus.multimesh
	for i in LOTUS_N:
		var e: Array = _lot[i]
		var age := float(e[1])
		if age >= LOTUS_LIFE:
			continue
		age += dt
		e[1] = age
		var grow := clampf(age / 0.14, 0.0, 1.0)
		var a := (1.0 - clampf((age - LOTUS_LIFE * 0.45) / (LOTUS_LIFE * 0.55), 0.0, 1.0)) * grow
		var s := LOTUS_SIZE * float(e[3]) * lerpf(0.35, 1.0, 1.0 - (1.0 - grow) * (1.0 - grow)) * (1.0 + 0.12 * clampf(age / LOTUS_LIFE, 0.0, 1.0))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(e[2])).scaled(Vector3(s, 1.0, s)), (e[0] as Vector3) + Vector3.UP * (0.05 + 0.002 * float(i))))
		mm.set_instance_color(i, Color(1, 1, 1, a))
	# 站定：脚下一圈若隐若现的莲台光（离地太高不显）
	var want := 1.0 if (not _dying and _spd < 0.8 and h < 1.6) else 0.0
	_pad_k = move_toward(_pad_k, want, dt / (0.5 if want > _pad_k else 0.25))
	_pad.visible = _pad_k > 0.01
	if _pad.visible:
		var pr := 0.95 * hero.global_basis.y.length()
		_pad.global_transform = Transform3D(Basis(Vector3.UP, _t * 0.4).scaled(Vector3(pr * 2.0, 1.0, pr * 2.0)), Vector3(p.x, g + 0.045, p.z))
		_pad_mat.set_shader_parameter("alpha", _pad_k * (0.5 + 0.12 * sin(_t * 2.2)))
		_pad_mat.set_shader_parameter("reveal", 0.85 + 0.15 * sin(_t * 1.3))


# ---------- 拳头上的佛光 ----------

func _build_fists() -> void:
	_fist_mat = FzFx.fx_mat(2, aw, 0.85)
	_fist_mat.set_shader_parameter("billboard", true)
	_fist_mat.set_shader_parameter("ring_r", 0.42)
	_fist_mat.render_priority = 2
	for i in 2:
		var q := MeshInstance3D.new()
		q.name = "FzFist%d" % i
		q.mesh = FzFx.quad()
		q.material_override = _fist_mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		q.top_level = true
		_fists.append(q)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.disable_fog = true
	_ring_mat.albedo_color = _ring_col()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.86
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	for i in 4:      # 右腕 / 右小臂 / 左腕 / 左小臂
		var r := MeshInstance3D.new()
		r.name = "FzRing%d" % i
		r.mesh = tm
		r.material_override = _ring_mat
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(r)
		r.top_level = true
		_sigils.append(r)


## 拳头在哪（right = 右手）：拳套的中心
func hand_pos(right := true) -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var j := hero.get("hand_r" if right else "hand_l") as Node3D
	if j == null:
		return _chest()
	return j.global_transform * Vector3(0, -0.07, 0)


func _tick_fists() -> void:
	var hy := hero.global_basis.y.length()
	for i in 2:
		var q: MeshInstance3D = _fists[i]
		q.visible = not _dying and _mode != "to"
		q.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.56 * hy), hand_pos(i == 0))
	_fist_mat.set_shader_parameter("flare", maxf(0.0, float(_fist_mat.get_shader_parameter("flare")) - 0.05))
	# 光环：套在前臂上（腕一圈、小臂一圈），绕着前臂慢慢转、呼吸；出掌 / 反震时鼓亮变大。拳上火光不画了（用户：不要这么复杂）
	for q: Variant in _fists:
		(q as Node3D).visible = false
	_sig_flare = maxf(_sig_flare - 0.04, 0.0)
	var breathe := 0.5 + 0.5 * sin(_t * 3.0)
	var vis := not _dying and _mode != "to" and hero.is_visible_in_tree()
	for i in _sigils.size():
		var r: MeshInstance3D = _sigils[i]
		if not is_instance_valid(r):
			continue
		r.visible = vis
		var right := i < 2
		var hp := hand_pos(right)
		var fj := hero.get("fore_r" if right else "fore_l") as Node3D
		var ep := fj.global_position if fj != null else hp + Vector3.UP * 0.3 * hy
		var ax := hp - ep
		ax = ax.normalized() if ax.length_squared() > 1e-5 else Vector3.UP
		var at := hp.lerp(ep, 0.12 if i % 2 == 0 else 0.6)
		var rad := (0.17 if i % 2 == 0 else 0.15) * hy * (1.0 + 0.45 * _sig_flare) * minf(_born * 1.6, 1.0)
		var ref := Vector3.FORWARD if absf(ax.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var x := ref.cross(ax).normalized()
		var bs := Basis(x, ax, x.cross(ax)).rotated(ax, _t * (2.2 if i % 2 == 0 else -1.6))
		bs = bs.rotated(x, 0.25)      # 稍微斜一点，转起来看得出是环
		r.global_transform = Transform3D(bs.scaled(Vector3(rad, rad * 1.6, rad)), at)
	var c := _ring_col()
	_ring_mat.albedo_color = Color(c.r, c.g, c.b, (0.55 + 0.3 * breathe + 0.3 * _sig_flare) * _sig_fade)


func _ring_col() -> Color:
	return Color(1.0, 0.55, 0.18) if aw else Color(1.0, 0.78, 0.4)


## 拳头上的火光鼓一下（出掌 / 反震）
func fist_flare(v := 1.0) -> void:
	if _fist_mat != null:
		_fist_mat.set_shader_parameter("flare", v)
	_sig_flare = maxf(_sig_flare, v)


# ---------- 描边（和觉醒描边共用那一遍，觉醒在的时候让给它）----------

func _find_owner() -> void:
	var n: Node = hero
	for i in 6:
		if n == null:
			break
		if n.get("_awake_fx") != null or n.has_method("awaken_fx"):
			_owner_wr = weakref(n)
			return
		var air: Variant = n.get("air")
		if air is Node and (air as Node).get("_awake_fx") != null:
			_owner_wr = weakref(air)
			return
		if air is Node and n is Player:
			_owner_wr = weakref(air)
			return
		n = n.get_parent()


func _awake_line_busy() -> bool:
	var o: Variant = _owner_wr.get_ref() if _owner_wr != null else null
	if o == null or not is_instance_valid(o):
		return false
	var af: Variant = (o as Object).get("_awake_fx")
	if af is Node and is_instance_valid(af) and (af as Node).has_method("strength"):
		return float((af as Node).call("strength")) > 0.001
	return false


func _set_line(k: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("set_outline"):
		return
	if absf(k - _line_set) < 0.01:
		return
	_line_set = k
	hero.call("set_outline", k, _line_col)


func _tick_line(dt: float) -> void:
	if _awake_line_busy():
		_line_set = -1.0       # 觉醒描边在管：等它收了再接回来
		return
	var want := 0.0 if _dying else OUTLINE_K * minf(_born * 2.0, 1.0)
	_set_line(want)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.5, 1.0)
	var vis := hero.is_visible_in_tree()
	_beads.visible = vis
	_lotus.visible = vis
	_tick_beads(dt)
	_tick_lotus(dt)
	_tick_fists()
	_tick_line(dt)


# ---------- 配色 / 摘掉 ----------

func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	FzFx.apply_pal(_mat, on, "armor")
	FzFx.apply_pal(_mat_bead, on, "bead")
	var p := FzFx.pal(on)
	var ms: Array = [_pad_mat, _fist_mat]
	if is_instance_valid(_lotus):
		ms.append(_lotus.material_override)
	for mv: Variant in ms:
		var m := mv as ShaderMaterial
		if m == null:
			continue
		m.set_shader_parameter("col", p["fx"])
		m.set_shader_parameter("hot", p["hot"])
		m.set_shader_parameter("ink", p["ink"])
		m.set_shader_parameter("deep", p["deep"])
	_line_col = Color(0.95, 0.42, 0.12) if on else Color(0.62, 0.38, 0.16)
	_line_set = -1.0
	if was != on:
		_pulse(1.6, 0.7)
		_sig_flare = 1.0
		beads_mode("burst")


func _pulse(v: float, dur: float) -> void:
	_set_pulse(v)
	var tw := create_tween()
	tw.tween_method(_set_pulse, v, 0.0, dur)


func _set_pulse(x: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("pulse", x)
	if _mat_bead != null:
		_mat_bead.set_shader_parameter("pulse", x)


## 摘掉：臂铠抖动淡掉 + 胀开、念珠往外散、莲花不再开；fade 秒后删（<= 0 立刻删）
func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	if fade <= 0.0:
		_free_all()
		return
	beads_mode("burst")
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(_set_fade_all, 1.0, 0.0, fade)
	for p: Variant in _parts:
		if is_instance_valid(p):
			tw.tween_property(p, "scale", Vector3.ONE * 1.2, fade).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(_free_all)


func _set_fade_all(x: float) -> void:
	_sig_fade = x
	FzFx.set_fade(_mat, x)
	FzFx.set_fade(_mat_mark, x)
	FzFx.set_fade(_mat_bead, x)
	if _mat != null:
		_mat.set_shader_parameter("pulse", (1.0 - x) * 1.2)


func _free_all() -> void:
	for p: Variant in _parts:
		if is_instance_valid(p):
			(p as Node).queue_free()
	_parts.clear()
	queue_free()


func parts_n() -> int:
	return _parts.size()


## 预热：一套臂铠（实例化的念珠 / 莲花在 FzFx.warm_nodes 里）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	var mm := build_meshes({"head": AABB(Vector3(-0.3, 0.0, -0.28), Vector3(0.6, 0.62, 0.56)),
		"upper": AABB(Vector3(-0.24, 0.0, -0.12), Vector3(0.48, 0.32, 0.27)), "hand": 0.09, "sh": Vector3(0.24, 0.26, 0.0), "key": "warm"})
	for k: String in ["hand_r", "mark"]:
		var mi := MeshInstance3D.new()
		mi.mesh = mm[k]
		mi.material_override = FzFx.half_mat(k == "hand_r", "mark" if k == "mark" else "armor")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	return out
