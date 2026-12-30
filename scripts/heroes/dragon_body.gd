extends RefCounted
## 化龙果实的外形（2026-11-26，模型工作者）：半龙挂件 + 整条神龙。全是静态函数，preload 了用：
##   const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
## 半龙：龙角（头）、龙爪（双手）、前臂龙鳞、肩甲龙鳞 + 背脊龙鳍（上躯干），方块拼的、尖端发光，挂在 VoxelHero 的关节上
##   （本机主角 player.hero、联机木偶 remote_player.hero 都是 VoxelHero → 同一个函数）；都在 player.visual 下面，觉醒演出的剪影遮罩能扫到。
## 整条神龙：make_serpent() → dragon_serpent.gd 节点（ShenLong 网格 + dragon_bend 着色器沿脊线弯）。
## 规矩：被 preload 的脚本不用 static var 攥网格 / 材质；挂件网格缓存在 Vfx.root 的 meta 上（has_meta 先查）。

const Serpent := preload("res://scripts/heroes/dragon_serpent.gd")
const HeroSkinS := preload("res://scripts/hero_skin.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_HALF_LINE := preload("res://shaders/dragon_half_outline.gdshader")

const HALF_NAME := "DragonHalf"
## 挂件整体放大（游戏镜头 5~7 米外要读得出来，比写实的大一圈）
const PART_K := 1.25

## 半龙配色：平时 = 苍白蓝身 + 青光 + 金饰（和神龙模型的蓝白金一套）；觉醒 = 金身 + 赤根 + 橙红光 + 白金饰
const PAL := {
	"hi": Color(0.4, 0.74, 1.0), "lo": Color(0.035, 0.09, 0.36), "glow": Color(0.42, 0.95, 1.0), "accent": Color(0.98, 0.76, 0.3),
	"line": Color(0.03, 0.06, 0.15),
}
const PAL_AW := {
	"hi": Color(1.0, 0.84, 0.38), "lo": Color(0.42, 0.03, 0.03), "glow": Color(1.0, 0.42, 0.1), "accent": Color(1.0, 0.95, 0.75),
	"line": Color(0.16, 0.02, 0.01),
}


# ---------------------------------------------------------------- 整条神龙

## 返回 dragon_serpent.gd 节点（未加入场景树）。加进树后 reset(head, fwd) 再每帧 drive(head)
static func make_serpent(length_m := 10.0) -> Node3D:
	var d: Node3D = Serpent.new()
	d.name = "ShenLong"
	d.set("length_m", length_m)
	return d


## 盘旋路径：绕 center 转 turns 圈、半径 radius、一共升 rise 米；u 0 … 1 沿路径
static func coil_point(center: Vector3, radius: float, rise: float, turns: float, u: float) -> Vector3:
	var a := u * turns * TAU
	return center + Vector3(cos(a) * radius, u * rise, sin(a) * radius)


# ---------------------------------------------------------------- 半龙挂件

## hero = VoxelHero（方块人或蒙皮英雄）。已经挂着就只换配色、返回原来那个
static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	var old := hero.get_node_or_null(HALF_NAME) as Node3D
	if old != null:
		set_half_aw(hero, aw)
		return old
	var holder := Node3D.new()
	holder.name = HALF_NAME
	hero.add_child(holder)
	var mat := ShaderMaterial.new()
	mat.shader = SH_HALF
	var line := ShaderMaterial.new()
	line.shader = SH_HALF_LINE
	mat.next_pass = line
	holder.set_meta("mat", mat)
	holder.set_meta("aw", aw)
	holder.set_meta("pale", _pale(hero))
	_apply_pal(mat, aw, _pale(hero))
	mat.set_shader_parameter("fade", 1.0)
	line.set_shader_parameter("fade", 1.0)
	var meshes := _half_meshes(hero)
	var parts: Array = []
	var slots := [["head", "horn"], ["upper", "torso"], ["hand_r", "claw_r"], ["hand_l", "claw_l"]]
	if not Vfx.lite:
		slots.append(["fore_r", "fore_r"])
		slots.append(["fore_l", "fore_l"])
	var i := 0
	for sl: Array in slots:
		var joint := hero.get(str(sl[0])) as Node3D
		var mesh: Mesh = meshes.get(sl[1], null)
		if joint == null or mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "DragonHalf_" + str(sl[1])
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		joint.add_child(mi)
		parts.append(mi)
		# 长出来：从小弹到原大，一件接一件
		mi.scale = Vector3.ONE * 0.05
		var tw := mi.create_tween()
		tw.tween_interval(0.035 * float(i))
		tw.tween_property(mi, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		i += 1
	holder.set_meta("parts", parts)
	_pulse(holder, mat, 1.2, 0.5)
	return holder


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var holder := hero.get_node_or_null(HALF_NAME)
	if holder == null or not holder.has_meta("mat"):
		return
	var mat: ShaderMaterial = holder.get_meta("mat")
	var was: bool = holder.get_meta("aw") if holder.has_meta("aw") else false
	holder.set_meta("aw", aw)
	_apply_pal(mat, aw, holder.has_meta("pale") and bool(holder.get_meta("pale")))
	if was != aw:
		_pulse(holder, mat, 1.4, 0.6)


## 摘掉：抖动渐隐 + 稍微胀开，fade 秒后删（fade <= 0 立刻删）
static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var holder := hero.get_node_or_null(HALF_NAME)
	if holder == null:
		return
	holder.name = HALF_NAME + "_out"       # 渐隐期间马上再挂一套也不冲突
	var parts: Array = holder.get_meta("parts") if holder.has_meta("parts") else []
	var mat: ShaderMaterial = holder.get_meta("mat") if holder.has_meta("mat") else null
	if fade <= 0.0 or mat == null:
		for p: Variant in parts:
			if is_instance_valid(p):
				(p as Node).queue_free()
		holder.queue_free()
		return
	var line := mat.next_pass as ShaderMaterial
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(x: float) -> void:
		mat.set_shader_parameter("fade", x)
		mat.set_shader_parameter("pulse", (1.0 - x) * 1.2)
		if line != null:
			line.set_shader_parameter("fade", x), 1.0, 0.0, fade)
	for p: Variant in parts:
		if is_instance_valid(p):
			tw.tween_property(p, "scale", Vector3.ONE * 1.18, fade).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		for p: Variant in parts:
			if is_instance_valid(p):
				(p as Node).queue_free()
		if is_instance_valid(holder):
			holder.queue_free())


## 浅色（白 / 青）皮肤的英雄：苍鸿（canghong）、霜华（evelyn）
static func _pale(hero: Node3D) -> bool:
	if hero == null or not hero.has_method("skin_key"):
		return false
	var k := str(hero.call("skin_key"))
	return k == "canghong" or k == "evelyn"


static func has_half(hero: Node3D) -> bool:
	return hero != null and is_instance_valid(hero) and hero.get_node_or_null(HALF_NAME) != null


## 挂件的发光件位置（特效挂点）：which = "claw_r" / "claw_l" / "horn"；没挂返回 null
static func part_node(hero: Node3D, which: String) -> Node3D:
	if not has_half(hero):
		return null
	var holder := hero.get_node(HALF_NAME)
	if not holder.has_meta("parts"):
		return null
	for p: Variant in holder.get_meta("parts"):
		if is_instance_valid(p) and str((p as Node).name) == "DragonHalf_" + which:
			return p
	return null


## pale（2026-11-26 审查）：白 / 青色皮肤的英雄（苍鸿、霜华）身上，平时的苍青挂件和皮肤糊在一起 —— 身子压深三成（金饰不动）。
## 发光 ×1.4（从身后 6 米外，龙爪 / 背鳍的尖要亮得出来）
static func _apply_pal(mat: ShaderMaterial, aw: bool, pale := false) -> void:
	var p: Dictionary = PAL_AW if aw else PAL
	var hi: Color = p["hi"]
	var lo: Color = p["lo"]
	if pale and not aw:
		hi = hi.darkened(0.32)
		lo = lo.darkened(0.3)
	mat.set_shader_parameter("col_hi", hi)
	mat.set_shader_parameter("col_lo", lo)
	mat.set_shader_parameter("col_glow", p["glow"])
	mat.set_shader_parameter("col_accent", p["accent"])
	mat.set_shader_parameter("glow_k", 4.3 if aw else 3.6)
	var line := mat.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("line_color", p["line"])


static func _pulse(holder: Node, mat: ShaderMaterial, v: float, dur: float) -> void:
	mat.set_shader_parameter("pulse", v)
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void: mat.set_shader_parameter("pulse", x), v, 0.0, dur)


# ---------------------------------------------------------------- 挂件网格

## 按英雄的体型量出挂点（关节本地坐标，米）
static func _metrics(hero: Node3D) -> Dictionary:
	var m := {"key": "block"}
	var head_box := AABB(Vector3(-0.3, 0.0, -0.28), Vector3(0.6, 0.62, 0.56))
	var upper_box := AABB(Vector3(-0.24, 0.0, -0.12), Vector3(0.48, 0.32, 0.27))
	var hand_len := 0.09
	var skin: Variant = hero.get("skin")
	if skin != null and hero.has_method("skin_key"):
		var key: String = hero.call("skin_key")
		if HeroSkinS.SKINS.has(key):
			var def: Dictionary = HeroSkinS.SKINS[key]
			var k := float(def["scale"])
			var cubes: Dictionary = def.get("cubes", {})
			m["key"] = key
			if cubes.has("head"):
				var hc: Array = cubes["head"]
				head_box = _cubes_box(hc.slice(0, hc.size() - 1) if hc.size() >= 4 else hc, k)
			if cubes.has("upper"):
				upper_box = _cubes_box(cubes["upper"], k)
			if cubes.has("hand"):
				hand_len = _cubes_box(cubes["hand"], k).size.y
	else:
		for pair: Array in [["head", "head"], ["upper", "upper"]]:
			var mi := hero.get(str(pair[0])) as MeshInstance3D
			if mi != null and mi.mesh != null:
				if pair[1] == "head":
					head_box = mi.mesh.get_aabb()
				else:
					upper_box = mi.mesh.get_aabb()
		var hm := hero.get("hand_r") as MeshInstance3D
		if hm != null and hm.mesh != null:
			hand_len = hm.mesh.get_aabb().size.y
	m["head"] = head_box
	m["upper"] = upper_box
	m["hand"] = hand_len
	var arm := hero.get("arm_r") as Node3D
	m["sh"] = arm.position if arm != null else Vector3(0.24, 0.26, 0.0)
	return m


static func _cubes_box(cubes: Array, k: float) -> AABB:
	var b := AABB()
	var first := true
	for c: Array in cubes:
		var lo := Vector3(float(c[0]), float(c[1]), float(c[2])) * k
		var hi := Vector3(float(c[3]), float(c[4]), float(c[5])) * k
		var cb := AABB(lo, hi - lo)
		b = cb if first else b.merge(cb)
		first = false
	return b


## 各件网格（按体型缓存在 Vfx.root 的 meta 上）
static func _half_meshes(hero: Node3D) -> Dictionary:
	var m := _metrics(hero)
	var ck := "dragon_half_" + str(m["key"])
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(ck):
		return Vfx.root.get_meta(ck)
	var out := _build_meshes(m)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(ck, out)
	return out


static func _build_meshes(m: Dictionary, horn_only := false) -> Dictionary:
	var out := {}
	var hb: AABB = m["head"]
	var ub: AABB = m["upper"]
	var hl: float = m["hand"]
	var sh: Vector3 = m["sh"]
	var K := PART_K
	# ---- 龙角：从头顶两侧往后上方扬起、往外张开的鹿角形，三处分叉，根深蓝 → 尖端发光；角根一圈金箍；额前一颗龙珠
	var st := _begin()
	var hs := clampf(hb.size.x / 0.6, 0.9, 1.3) * K * 1.15
	for sx: float in [-1.0, 1.0]:
		var b := Vector3(sx * hb.size.x * 0.32, hb.end.y - 0.03, hb.get_center().z + 0.02)
		var p1 := b + Vector3(sx * 0.1, 0.16, 0.03) * hs
		var p2 := p1 + Vector3(sx * 0.11, 0.14, 0.12) * hs
		var p3 := p2 + Vector3(sx * 0.05, 0.08, 0.17) * hs
		var hint := Vector3(sx, 0.0, 0.0)
		_prism(st, b, p1, 0.085 * hs, 0.07 * hs, 0.085 * hs, 0.07 * hs, hint, Vector2(0.05, 0.4), Vector2(0.0, 0.1), 0.0)
		_prism(st, p1, p2, 0.07 * hs, 0.05 * hs, 0.07 * hs, 0.05 * hs, hint, Vector2(0.4, 0.75), Vector2(0.1, 0.5), 0.0)
		_prism(st, p2, p3, 0.05 * hs, 0.006, 0.05 * hs, 0.006, hint, Vector2(0.75, 1.0), Vector2(0.5, 1.0), 0.0)
		_prism(st, p1, p1 + Vector3(sx * 0.03, 0.16, -0.05) * hs, 0.045 * hs, 0.005, 0.045 * hs, 0.005, hint, Vector2(0.5, 1.0), Vector2(0.2, 1.0), 0.0)
		_prism(st, p2, p2 + Vector3(sx * 0.08, 0.13, -0.01) * hs, 0.04 * hs, 0.005, 0.04 * hs, 0.005, hint, Vector2(0.75, 1.0), Vector2(0.5, 1.0), 0.0)
		var pm := p2.lerp(p3, 0.5)
		_prism(st, pm, pm + Vector3(sx * 0.02, 0.09, 0.02) * hs, 0.03 * hs, 0.004, 0.03 * hs, 0.004, hint, Vector2(0.85, 1.0), Vector2(0.7, 1.0), 0.0)
		# 角根的金箍
		_prism(st, b - Vector3(0, 0.04, 0) * hs, b + Vector3(sx * 0.012, 0.035, 0.004) * hs, 0.115 * hs, 0.1 * hs, 0.115 * hs, 0.1 * hs, Vector3(0, 0, 1), Vector2(0.6, 0.9), Vector2(0.0, 0.15), 1.0)
	# 额前龙珠（菱形）
	var gem := Vector3(0.0, hb.position.y + hb.size.y * 0.62, hb.position.z - 0.012)
	_prism(st, gem - Vector3(0, 0.05, 0) * hs, gem, 0.01, 0.05 * hs, 0.01, 0.03 * hs, Vector3(0, 0, -1), Vector2(0.8, 1.0), Vector2(0.6, 1.0), 0.0)
	_prism(st, gem, gem + Vector3(0, 0.05, 0) * hs, 0.05 * hs, 0.01, 0.03 * hs, 0.01, Vector3(0, 0, -1), Vector2(1.0, 0.8), Vector2(1.0, 0.6), 0.0)
	out["horn"] = st.commit()
	# 独立预热只把龙角交给材质样本。其余五件会在这里建完立刻丢弃，真实挂件仍按英雄体型建全套。
	if horn_only:
		return out

	# ---- 上躯干：肩头三层往外下方叠的龙鳞（宽、尖，根深尖亮）+ 背脊一排往后扬的龙鳍
	st = _begin()
	var ss := clampf(ub.size.x / 0.48, 0.9, 1.35) * K
	for sx: float in [-1.0, 1.0]:
		var s0 := Vector3(sx * absf(sh.x), sh.y + 0.05, sh.z)
		for i in 3:
			var fi := float(i)
			var c := s0 + Vector3(sx * (0.02 + 0.04 * fi), 0.05 - 0.065 * fi, 0.0) * ss
			var a := c + Vector3(-sx * 0.06, 0.025, 0.0) * ss
			var tip := c + Vector3(sx * (0.15 - 0.015 * fi), -0.07, 0.0) * ss
			var w := (0.22 - 0.035 * fi) * ss
			_prism(st, a, tip, w, 0.03 * ss, 0.04 * ss, 0.012, Vector3.UP, Vector2(0.0, 0.75), Vector2(0.0, 0.95), 0.0)
			# 鳞根压一道金边
			_prism(st, a + Vector3(0, 0.012, 0) * ss, a + Vector3(sx * 0.03, 0.0, 0) * ss, w * 1.02, w * 0.98, 0.045 * ss, 0.04 * ss, Vector3.UP, Vector2(0.6, 0.9), Vector2(0.0, 0.1), 1.0)
		# 肩头金钉
		var top := s0 + Vector3(0.0, 0.05, 0.0) * ss
		_prism(st, top, top + Vector3(sx * 0.02, 0.07, 0) * ss, 0.055 * ss, 0.012, 0.055 * ss, 0.012, Vector3(0, 0, 1), Vector2(0.7, 1.0), Vector2(0.1, 0.6), 1.0)
	var back := ub.end.z + 0.01
	var y0 := ub.position.y - 0.1
	var y1 := ub.end.y - 0.01
	for i in 5:
		var t := float(i) / 4.0
		var y := lerpf(y1, y0, t)
		var hgt := lerpf(0.27, 0.14, t) * ss
		var base := Vector3(0.0, y, back - 0.03)
		var tip := base + Vector3(0.0, hgt * 0.55, hgt)
		_prism(st, base, tip, 0.12 * ss * (1.0 - 0.3 * t), 0.006, 0.032 * ss, 0.006, Vector3.RIGHT, Vector2(0.1, 1.0), Vector2(0.05, 1.0), 0.0)
	out["torso"] = st.commit()

	# ---- 龙爪：三根弯钩 + 拇指钩，从掌心往外伸、尖端往前勾；手背一块金护甲
	for side: String in ["r", "l"]:
		var sx := 1.0 if side == "r" else -1.0
		st = _begin()
		var cs := K * 1.4
		for j in 3:
			var x := (float(j) - 1.0) * 0.036
			var a := Vector3(x, -hl * 0.5, -0.01)
			var b := a + Vector3(x * 0.4, -0.1, -0.03) * cs
			var c := b + Vector3(x * 0.3, -0.075, -0.08) * cs
			var hint := Vector3(1, 0, 0)
			_prism(st, a, b, 0.032 * cs, 0.026 * cs, 0.032 * cs, 0.026 * cs, hint, Vector2(0.2, 0.6), Vector2(0.3, 0.7), 0.0)
			_prism(st, b, c, 0.026 * cs, 0.004, 0.026 * cs, 0.004, hint, Vector2(0.6, 1.0), Vector2(0.7, 1.0), 0.0)
		var inn := -sx
		var ta := Vector3(inn * 0.045, -hl * 0.3, -0.03)
		var tb := ta + Vector3(inn * 0.035, -0.05, -0.05) * cs
		_prism(st, ta, tb, 0.026 * cs, 0.02 * cs, 0.026 * cs, 0.02 * cs, Vector3(1, 0, 0), Vector2(0.45, 0.8), Vector2(0.25, 0.6), 0.0)
		_prism(st, tb, tb + Vector3(inn * 0.005, -0.035, -0.055) * cs, 0.02 * cs, 0.003, 0.02 * cs, 0.003, Vector3(1, 0, 0), Vector2(0.8, 1.0), Vector2(0.6, 1.0), 0.0)
		# 手背护甲（腕到指根）
		_prism(st, Vector3(0, 0.02, 0.03), Vector3(0, -hl * 0.6, 0.035), 0.11 * K, 0.1 * K, 0.03 * K, 0.025 * K, Vector3(0, 0, 1), Vector2(0.6, 0.9), Vector2(0.0, 0.2), 1.0)
		out["claw_" + side] = st.commit()
		# 前臂外侧三片龙鳞（往肘后翘，尖上发光）
		st = _begin()
		for i in 3:
			var y := -0.03 - 0.065 * float(i)
			var a := Vector3(sx * 0.05, y, 0.0)
			var e := a + Vector3(sx * 0.03, -0.085, 0.01) * K
			_prism(st, a, e, 0.11 * K, 0.02, 0.026 * K, 0.008, Vector3(sx, 0, 0), Vector2(0.4, 1.0), Vector2(0.05, 0.9), 0.0)
		out["fore_" + side] = st.commit()
	return out


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## 方截面的锥台（a → b）：a 端宽 wa / 厚 ha，b 端 wb / hb；up_hint 定截面朝向（厚度方向 ≈ hint 在截面上的投影）
## shade / glow：两端的明暗、发光（UV）；acc：金饰（UV2.x）。TANGENT 写「从中轴往外」（描边往外撑）
static func _prism(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float,
		up_hint: Vector3, shade: Vector2, glow: Vector2, acc: float) -> void:
	var d := b - a
	if d.length_squared() < 1e-10:
		return
	d = d.normalized()
	var up := up_hint - d * up_hint.dot(d)
	if up.length_squared() < 1e-6:
		up = Vector3.UP - d * d.y
		if up.length_squared() < 1e-6:
			up = Vector3.FORWARD - d * d.z
	up = up.normalized()
	var side := d.cross(up).normalized()
	# 六面共用八个角。描边方向由角与所属端的中轴决定，按角求一次，避免每个三角形重复归一化。
	const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	const FACES := [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [3, 2, 1, 0], [4, 5, 6, 7]]
	var p: Array[Vector3] = []
	p.resize(8)
	var tangents: Array[Plane] = []
	tangents.resize(8)
	for i in 4:
		var q: Vector2 = CORNERS[i]
		p[i] = a + side * q.x * wa * 0.5 + up * q.y * ha * 0.5
		p[i + 4] = b + side * q.x * wb * 0.5 + up * q.y * hb * 0.5
		tangents[i] = _outline_tangent(p[i] - a)
		tangents[i + 4] = _outline_tangent(p[i + 4] - b)
	var ua := Vector2(shade.x, glow.x)
	var ub := Vector2(shade.y, glow.y)
	var uv: Array[Vector2] = [ua, ua, ua, ua, ub, ub, ub, ub]
	# 轴心参与翻面判定，保留原加法顺序，尤其不能把端面的轴心直接换成端点近似。
	var mid := (a + a + b + b) * 0.25
	for i in 4:
		_face(st, p, FACES[i], mid, tangents, uv, acc)
	_face(st, p, FACES[4], (a + a + a + a) * 0.25, tangents, uv, acc)
	_face(st, p, FACES[5], (b + b + b + b) * 0.25, tangents, uv, acc)


static func _outline_tangent(out: Vector3) -> Plane:
	# 尖端可能落在中轴上，此时仍需按各自面法线描边，先以零距离标记，不能复用邻面的法线。
	if out.length_squared() > 1e-10:
		return Plane(out.normalized(), 1.0)
	return Plane()


# 赤棘血池等单独提交四边形，仍接受逐角的轴与色阶，沿用锥台同一套绕序与退化面处理。
static func _quad(st: SurfaceTool, p: Array, axis: Array, sh: Array, gl: Array, acc: float) -> void:
	const FACE := [0, 1, 2, 3]
	var tangents: Array[Plane] = []
	var uv: Array[Vector2] = []
	for i in 4:
		tangents.append(_outline_tangent(p[i] - axis[i]))
		uv.append(Vector2(sh[i], gl[i]))
	var ax: Vector3 = (axis[0] + axis[1] + axis[2] + axis[3]) * 0.25
	_face(st, p, FACE, ax, tangents, uv, acc)


static func _face(st: SurfaceTool, p: Array, face: Array, ax: Vector3, tangents: Array[Plane], uv: Array[Vector2], acc: float) -> void:
	var p0: Vector3 = p[face[0]]
	var p1: Vector3 = p[face[1]]
	var p2: Vector3 = p[face[2]]
	var p3: Vector3 = p[face[3]]
	var n: Vector3 = (p1 - p0).cross(p3 - p0)
	if n.length_squared() < 1e-14:
		n = (p2 - p1).cross(p0 - p1)
	# 朝外：法线应背离中轴
	var ctr: Vector3 = (p0 + p1 + p2 + p3) * 0.25
	var flip: bool = n.dot(ctr - ax) < 0.0
	if flip:
		n = -n
	n = n.normalized() if n.length_squared() > 1e-14 else Vector3.UP
	# 同一面的两个三角形沿用同一法线与金饰标记。制网器会继承上次设置，只在切面时写一次。
	const FRONT := [0, 1, 2, 0, 2, 3]
	const BACK := [0, 2, 1, 0, 3, 2]
	var order := FRONT if flip else BACK
	st.set_normal(n)
	st.set_uv2(Vector2(acc, 0.0))
	for k: int in order:
		var i: int = face[k]
		var tangent := tangents[i]
		st.set_tangent(tangent if tangent.d != 0.0 else Plane(n, 1.0))
		st.set_uv(uv[i])
		st.add_vertex(p[i])


# ---------------------------------------------------------------- 预热

## 着色器预热：一条实体神龙（带描边）、一条灵体、一套半龙挂件（材质各一个）
static func warm_nodes() -> Array:
	var out: Array = []
	# 两件样本按原顺序分别提交，彼此不共享可写材质，逐件绘制完就能释放对应的一对。
	for look in [Serpent.WarmLook.SOLID, Serpent.WarmLook.GHOST]:
		var sample := Serpent.new(look)
		sample.name = "ShenLong"
		sample.length_m = 3.0
		out.append(sample)
	var holder := Node3D.new()
	holder.name = "DragonHalfWarm"
	var mat := ShaderMaterial.new()
	mat.shader = SH_HALF
	var line := ShaderMaterial.new()
	line.shader = SH_HALF_LINE
	mat.next_pass = line
	_apply_pal(mat, false)
	mat.set_shader_parameter("fade", 1.0)
	line.set_shader_parameter("fade", 1.0)
	# 沿用同一套头部尺寸和制网逻辑，避免预热与正式龙角的顶点属性不一致。
	var mm := _build_meshes({"head": AABB(Vector3(-0.3, 0.0, -0.28), Vector3(0.6, 0.62, 0.56)),
		"upper": AABB(Vector3(-0.24, 0.0, -0.12), Vector3(0.48, 0.32, 0.27)), "hand": 0.09, "sh": Vector3(0.24, 0.26, 0.0)}, true)
	var mi := MeshInstance3D.new()
	mi.mesh = mm["horn"]
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	out.append(holder)
	return out
