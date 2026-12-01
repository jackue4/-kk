extends RefCounted
## 法诀 · 画面（全是静态函数，本机 / 试诀台 / 别人机器上都调它）。
## 手法照 _tasks/vfx/传承特效手册.md：主体 = 深色本体 + 一线亮 + 墨边的实体（不做半透光团）；出手 / 沿路 / 命中用立着的空间波动、针芒、斩线；
## 平时不闪全屏、不切镜头。节点都挂 Vfx.root，延时回调只用节点自己的 tween。
## 故意不写 class_name：const FjFx := preload("res://scripts/fajue/fj_fx.gd")。

const FjMesh := preload("res://scripts/fajue/fj_mesh.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const BLADE := preload("res://shaders/fj_blade.gdshader")
const ICE := preload("res://shaders/fj_ice.gdshader")
const RUNE := preload("res://shaders/fj_rune.gdshader")
const FROST := preload("res://shaders/fj_frost.gdshader")
const OUTLINE := preload("res://shaders/dragon_half_outline.gdshader")
const CombatWord := preload("res://scripts/combat_word.gd")
const Sfx := preload("res://scripts/sfx.gd")

const GOLD := Color(1.0, 0.88, 0.58)
const INK := Color(0.03, 0.02, 0.08)
## 飞行物画多大（网格本身约 2.3 / 1.55 米长）：从身后的跟随镜头看过去是迎着截面看的，得够大才读得出
const BODY_K := {"sword": 1.3, "ice": 1.75}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


## 一道法术的三档色：{hi 亮线, col 本色, dark 暗部, spell}
static func pal(spell: String) -> Dictionary:
	var sp: Dictionary = FjDefs.SPELLS[spell]
	return {"hi": sp["hi"], "col": sp["col"], "dark": sp["dark"], "spell": spell}


# ------------------------------------------------------------------ 本体

static func _outline(dark: Color, width: float) -> ShaderMaterial:
	var o := ShaderMaterial.new()
	o.shader = OUTLINE
	o.set_shader_parameter("line_color", dark.darkened(0.45))
	o.set_shader_parameter("width", width)
	o.set_shader_parameter("fade", 1.0)
	return o


## 飞剑 / 玄冰锥的实体。返回的节点 meta "mat" = 本体材质（glow / fade 可调），尖朝 −Z。
static func body(spell: String, k := 1.0) -> MeshInstance3D:
	var p := pal(spell)
	var mi := MeshInstance3D.new()
	var m := ShaderMaterial.new()
	if spell == "ice":
		mi.mesh = FjMesh.shard()
		m.shader = ICE
		m.set_shader_parameter("col_edge", p["hi"])
		m.set_shader_parameter("col_body", p["col"])
		m.set_shader_parameter("col_deep", p["dark"])
	else:
		mi.mesh = FjMesh.sword()
		m.shader = BLADE
		m.set_shader_parameter("col_edge", p["hi"])
		m.set_shader_parameter("col_body", p["col"])
		m.set_shader_parameter("col_dark", p["dark"])
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("glow", 0.0)
	m.set_shader_parameter("fade", 1.0)
	m.next_pass = _outline(p["dark"] as Color, 0.016)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * float(BODY_K[spell]) * k
	mi.set_meta("mat", m)
	return mi


## 指定颜色的丝带拖尾（元素纹身后那一道）
static func trail_col(point_fn: Callable, hi: Color, col: Color, width: float, life: float) -> Trail3D:
	var t := Trail3D.new()
	t.width = width
	t.lifetime = life
	t.min_px = 2.0
	t.smooth = 1
	t.taper = 1.4
	t.point_fn = point_fn
	t.emitting = true
	t.material_override = MeshLib.trail_material(hi, col, 0, 1.2)
	Vfx.root.add_child(t)
	return t


## 丝带拖尾（项目里的 Trail3D），挂在 Vfx.root 下；谁建的谁负责 queue_free
static func trail(point_fn: Callable, spell: String, width: float, life: float, gold := false) -> Trail3D:
	var p := pal(spell)
	var t := Trail3D.new()
	t.width = width
	t.lifetime = life
	t.min_px = 2.6
	t.smooth = 1
	t.taper = 1.3
	t.point_fn = point_fn
	t.emitting = true
	# 神通：芯子是金的（一眼看出这不是寻常法术）
	var core: Color = Color(1.0, 0.93, 0.7) if gold else (p["hi"] as Color)
	var edge: Color = (p["col"] as Color).lerp(GOLD, 0.3) if gold else (p["col"] as Color)
	t.material_override = MeshLib.trail_material(core, edge, 0, 1.35 if gold else 1.25)
	Vfx.root.add_child(t)
	return t


# ------------------------------------------------------------------ 八卦法阵

## 一面法阵（方片 + fj_rune）。朝向：片的 +Z = normal。返回节点，meta "mat"。
static func rune(pos: Vector3, normal: Vector3, radius: float, spell: String, opts := {}) -> MeshInstance3D:
	var p := pal(spell)
	var m := ShaderMaterial.new()
	m.shader = RUNE
	m.render_priority = int(opts.get("prio", 2))
	m.set_shader_parameter("col_line", opts.get("line", GOLD))
	m.set_shader_parameter("col_glow", p["col"])
	m.set_shader_parameter("col_ink", INK)
	m.set_shader_parameter("alpha", float(opts.get("alpha", 1.0)))
	m.set_shader_parameter("open", float(opts.get("open", 1.0)))
	m.set_shader_parameter("spin", randf() * TAU)
	m.set_shader_parameter("spin_in", 0.0)
	m.set_shader_parameter("taiji", float(opts.get("taiji", 1.0)))
	m.set_shader_parameter("hole", float(opts.get("hole", 0.0)))
	m.set_shader_parameter("fill", float(opts.get("fill", 0.0)))
	m.set_shader_parameter("pulse", float(opts.get("pulse", -1.0)))
	m.set_shader_parameter("flare", 0.0)
	m.set_shader_parameter("lit_n", 8.0)
	var mi := MeshInstance3D.new()
	mi.mesh = FjMesh.quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("mat", m)
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(face_basis(normal).scaled(Vector3.ONE * radius * 2.0), pos)
	return mi


## 片的 +Z 对着 normal 的一组基
static func face_basis(normal: Vector3) -> Basis:
	var z := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.BACK
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var x := ref.cross(z).normalized()
	return Basis(x, z.cross(x), z)


## 一闪而过的法阵：画出来 → 转着停一会儿 → 淡掉
static func rune_flash(pos: Vector3, normal: Vector3, radius: float, spell: String, hold := 0.25, opts := {}) -> MeshInstance3D:
	if not ok():
		return null
	var o := opts.duplicate()
	o["open"] = 0.0
	var mi := rune(pos, normal, radius, spell, o)
	var m: ShaderMaterial = mi.get_meta("mat")
	var s0 := float(m.get_shader_parameter("spin"))
	var total := 0.14 + hold + 0.22
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "shader_parameter/open", 1.0, 0.14)
	tw.tween_property(m, "shader_parameter/spin", s0 + float(opts.get("turn", 1.6)), total)
	tw.tween_property(m, "shader_parameter/spin_in", -3.0, total)
	tw.tween_property(m, "shader_parameter/flare", 0.0, 0.3).from(1.0)
	tw.tween_property(m, "shader_parameter/alpha", 0.0, 0.22).set_delay(0.14 + hold)
	tw.chain().tween_callback(mi.queue_free)
	return mi


# ------------------------------------------------------------------ 出手

## 盘口那一下：立着的空间波动 + 往前一小把针 + 星芒。k = 这一道的分量（化巨更大）
static func muzzle(pos: Vector3, dir: Vector3, spell: String, k := 1.0, swift := false) -> void:
	if not ok():
		return
	var p := pal(spell)
	var col: Color = p["col"]
	Vfx.glint(pos, p["hi"] as Color, 0.7 * k)
	CgFx.needles(pos, dir, 3, col, false, 1.5 * k, 0.22, 0.05, 7)
	if k > 1.2 or swift or not Vfx.lite:
		CgFx.ring_warp(pos + dir * 0.35, dir, (1.6 if swift else 0.95) * k, col, 0.32, 0.05 if swift else 0.035)
	if swift:
		CgFx.ring_warp(pos + dir * 1.6, dir, 1.0 * k, col, 0.26, 0.04)
		Vfx._slash(pos + dir * 2.4, dir, p["hi"] as Color, 5.5, 0.07, 0.16)


# ------------------------------------------------------------------ 命中

static func hit_sword(pos: Vector3, dir: Vector3, k := 1.0, heavy := false) -> void:
	if not ok():
		return
	var p := pal("sword")
	var col: Color = p["col"]
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	# 斩线：垂直于去向、随机歪一点。十几米外要看得见：线长三四米起
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var sw := d.cross(up).normalized().rotated(d, randf_range(-1.1, 1.1))
	CgFx.cut(pos, sw, (5.2 if heavy else 3.6) * k, col, false, 0.05, (1.5 if heavy else 1.0) * minf(k, 2.0))
	CgFx.needles(pos, (d * 0.5 + sw * 0.6).normalized(), 3, col, false, 2.8 * k, 0.28, 0.07, 9)
	CgFx.needles(pos, (d * 0.5 - sw * 0.6).normalized(), 3, col, false, 2.2 * k, 0.26, 0.06, 7)
	Vfx.line_sparks(pos, -d, p["hi"] as Color, 5 if Vfx.lite else 8, 9.0, 55.0, 0.28)
	Vfx.glint(pos, p["hi"] as Color, 1.1 * k)
	if heavy:
		Vfx.space_ring(pos, 1.9 * k, col, 0.38, 0.05)
		CgFx.needles(pos, d, 1, col, false, 3.4 * k, 0.36, 0.09, 16)
		CgFx.cut(pos, (sw * 0.3 + up).normalized(), 4.2 * k, col, false, 0.04, 1.1)


static func hit_ice(pos: Vector3, dir: Vector3, k := 1.0, heavy := false) -> void:
	if not ok():
		return
	var p := pal("ice")
	var col: Color = p["col"]
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	fragments(pos, "ice", 5 if Vfx.lite else 8, 9.0 * sqrt(k), 0.5 * k, -d * 0.4 + Vector3.UP * 0.5, 0.46)
	CgFx.needles(pos, -d, 1, col, false, 2.6 * k, 0.3, 0.08, 12)
	Vfx.glint(pos, p["hi"] as Color, 1.4 * k)
	Vfx.space_ring(pos, 1.3 * k, col, 0.32, 0.035)
	if heavy:
		Vfx.space_ring(pos, 2.2 * k, col, 0.4, 0.05)
		CgFx.needles(pos, Vector3.UP, 1, col, false, 3.6 * k, 0.38, 0.1, 16)


## 化巨砸实了：一圈冲击 + 平躺的波 + 扬尘（坑由 ctx.blast 另挖）
static func heavy_impact(pos: Vector3, dir: Vector3, spell: String, k: float, grounded: bool) -> void:
	if not ok():
		return
	var p := pal(spell)
	var col: Color = p["col"]
	Vfx.shockwave(pos, dir, col, 0.9 + 0.2 * k)
	if grounded:
		QiFx.wave(pos + Vector3(0.0, 0.15, 0.0), 2.6 * k, col, 0.45, false, 0.05)
		Vfx.dust(pos, 8 if Vfx.lite else 12, 5.0, 1.2)
	else:
		CgFx.ring_warp(pos, dir, 1.9 * k, col, 0.42, 0.06)


## 一把碎片（迸裂 / 冰锥命中 / 碎冰）：n 片小的本体往四周迸开、自旋、淡掉。bias = 整体偏向
static func fragments(pos: Vector3, spell: String, n: int, speed: float, size: float, bias := Vector3.ZERO, dur := 0.5, flat := false) -> void:
	if not ok() or n <= 0:
		return
	var p := pal(spell)
	var m := ShaderMaterial.new()
	if spell == "ice":
		m.shader = ICE
		m.set_shader_parameter("col_edge", p["hi"])
		m.set_shader_parameter("col_body", p["col"])
		m.set_shader_parameter("col_deep", p["dark"])
	else:
		m.shader = BLADE
		m.set_shader_parameter("col_edge", p["hi"])
		m.set_shader_parameter("col_body", p["col"])
		m.set_shader_parameter("col_dark", p["dark"])
	m.set_shader_parameter("glow", 0.35)
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("seed", randf())
	var holder := Node3D.new()
	Vfx.root.add_child(holder)
	holder.global_position = pos
	var mesh: Mesh = FjMesh.shard() if spell == "ice" else FjMesh.sword()
	var a0 := randf() * TAU
	for i in n:
		var ang := a0 + TAU * (float(i) + randf() * 0.5) / float(n)
		var d := Vector3(cos(ang), randf_range(-0.15, 0.55) if not flat else randf_range(-0.05, 0.12), sin(ang))
		d = (d + bias).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		var sc := size * randf_range(0.7, 1.2)
		mi.scale = Vector3.ONE * sc
		mi.position = d * 0.2
		var b := Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT)
		mi.basis = b.scaled(Vector3.ONE * sc)
		var reach := speed * dur * randf_range(0.55, 1.0) * 0.5
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "position", d * reach + Vector3(0.0, -0.6 * dur, 0.0), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		if spell == "ice":
			tw.tween_property(mi, "rotation", mi.rotation + Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5)), dur)
		tw.tween_property(mi, "scale", Vector3.ONE * sc * 0.35, dur * 0.5).set_delay(dur * 0.5)
	var tw2 := holder.create_tween()
	tw2.tween_property(m, "shader_parameter/fade", 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw2.tween_callback(holder.queue_free)


# ------------------------------------------------------------------ 冰：霜 / 冰刺 / 冰壳

## 地上一片霜：长出来 → 停 hold 秒 → 退
static func frost(pos: Vector3, radius: float, hold: float) -> void:
	if not ok():
		return
	var p := pal("ice")
	var m := ShaderMaterial.new()
	m.shader = FROST
	m.render_priority = 1
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_body", p["col"])
	m.set_shader_parameter("col_deep", p["dark"])
	m.set_shader_parameter("grow", 0.0)
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("noise_tex", MeshLib.noise_tex())
	var mi := MeshInstance3D.new()
	mi.mesh = FjMesh.quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(face_basis(Vector3.UP).scaled(Vector3.ONE * radius * 2.6), pos + Vector3(0.0, 0.06, 0.0))
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/grow", 1.0, 0.22).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(hold, 0.05))
	tw.tween_property(m, "shader_parameter/fade", 0.0, 0.5)
	tw.tween_callback(mi.queue_free)


static func ice_mat(frost_k := 0.0, clear_k := 0.0) -> ShaderMaterial:
	var p := pal("ice")
	var m := ShaderMaterial.new()
	m.shader = ICE
	m.set_shader_parameter("col_edge", p["hi"])
	m.set_shader_parameter("col_body", p["col"])
	m.set_shader_parameter("col_deep", p["dark"])
	m.set_shader_parameter("glow", 0.0)
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("frost", frost_k)
	m.set_shader_parameter("clear", clear_k)
	m.next_pass = _outline(p["dark"] as Color, 0.018)
	return m


## 一簇冰刺从地里顶出来（驻留的冰刺阵 / 冰锥落地）。返回节点；用 spikes_break 收掉
static func spikes(pos: Vector3, radius: float, n := 9) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = FjMesh.spike_cluster(n, randi() % 4)
	mi.material_override = ice_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_position = pos
	mi.rotation.y = randf() * TAU
	var full := Vector3(radius, radius * 1.5, radius)
	mi.scale = Vector3(radius * 0.7, 0.02, radius * 0.7)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", full, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return mi


static func spikes_break(mi: MeshInstance3D) -> void:
	if not is_instance_valid(mi):
		return
	var pos := mi.global_position
	var r := mi.scale.x
	mi.queue_free()
	if ok():
		fragments(pos + Vector3(0.0, r * 0.5, 0.0), "ice", 5 if Vfx.lite else 8, 7.0, 0.3 * maxf(r * 0.5, 0.8), Vector3.UP * 0.4, 0.5)


## 冻住的冰壳：裹在目标身上的一大块晶体。挂在 Vfx.root 下，由 fj_chill 每帧跟着目标
static func ice_block(pos: Vector3, w: float, h: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = FjMesh.ice_block()
	mi.material_override = ice_mat(0.5, 0.36)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_position = pos
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(w * 0.6, h * 0.5, w * 0.6)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(w, h, w), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var m: ShaderMaterial = mi.material_override
	var tw2 := mi.create_tween()
	tw2.tween_property(m, "shader_parameter/glow", 0.0, 0.3).from(1.0)
	return mi


## 冻住那一下
static func freeze_fx(pos: Vector3, grounded: bool) -> void:
	if not ok():
		return
	var p := pal("ice")
	var col: Color = p["col"]
	CgFx.needles(pos, Vector3.UP, 1, col, false, 2.4, 0.34, 0.08, 14)
	QiFx.wave(pos, 2.6, col, 0.4, true, 0.05)
	Vfx.glint(pos, p["hi"] as Color, 1.3)
	if grounded:
		frost(pos + Vector3(0.0, -1.0, 0.0), 1.8, 1.4)


## 碎冰（飞剑斩中冻住的目标）：整块冰壳炸开，这套系统里最响的一下
static func shatter_fx(pos: Vector3, dir: Vector3) -> void:
	if not ok():
		return
	var p := pal("ice")
	var col: Color = p["col"]
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	fragments(pos, "ice", 8 if Vfx.lite else 14, 13.0, 0.5, d * 0.5 + Vector3.UP * 0.2, 0.6)
	CgFx.needles(pos, d, 0, col, false, 4.2, 0.4, 0.11, 18)
	CgFx.needles(pos, Vector3.UP, 1, col, false, 3.0, 0.36, 0.09, 14)
	CgFx.cut(pos, d.cross(Vector3.UP).normalized() + Vector3.UP * 0.4, 5.0, (pal("sword")["col"]) as Color, false, 0.06, 1.5)
	Vfx.space_ring(pos, 2.4, col, 0.45, 0.07)
	CgFx.ring_warp(pos, d, 2.0, col, 0.4, 0.06)
	var star := Vfx._sprite(pos, p["hi"] as Color, 0, 1.0)
	Vfx._fade(star, Vector3.ONE * 4.2, 0.2)


# ------------------------------------------------------------------ 天降

## 头顶的天门（平躺、洞朝下）+ 地上的落点圈。lead = 从出现到落下来隔多久
const WARN := Color(1.0, 0.34, 0.2)


## warn = 这道冲着本机来：落点圈画成朱红、往里收的那道圈更亮，天门到地上拉一道细光柱，圈上题「天降」；ring_r = 圈多大（< 0 按 radius × 0.9）
static func sky_gate(top: Vector3, ground: Vector3, radius: float, spell: String, lead: float, has_ground: bool, warn := false, ring_r := -1.0) -> void:
	if not ok():
		return
	var p := pal(spell)
	var gate_opts := {"taiji": 0.0, "hole": 1.0, "fill": 0.5, "turn": 3.0}
	if warn:
		gate_opts["line"] = WARN.lightened(0.2)
	rune_flash(top, Vector3.DOWN, radius, spell, lead + 0.25, gate_opts)
	CgFx.ring_warp(top, Vector3.DOWN, radius * 1.25, (WARN if warn else p["col"]) as Color, 0.4, 0.05)
	if has_ground:
		var rr := ring_r if ring_r > 0.0 else radius * 0.9
		var mk_opts := {"taiji": 0.0, "fill": 0.25, "open": 0.0, "pulse": 0.95, "prio": 1}
		if warn:
			mk_opts["line"] = WARN
			mk_opts["fill"] = 0.42
		var mk := rune(ground + Vector3(0.0, 0.08, 0.0), Vector3.UP, rr, spell, mk_opts)
		mk.set_meta("fj_warn", warn)
		mk.set_meta("fj_lead", lead)
		var m: ShaderMaterial = mk.get_meta("mat")
		if warn:
			m.set_shader_parameter("col_glow", WARN)
			# 光柱：天门正下方一道细线，提示「从上面来」
			Vfx._stroke(ground + Vector3(0.0, 0.1, 0.0), top, Color(WARN, 0.85), 0.16, lead, 0.18)
			Vfx._stroke(ground + Vector3(0.0, 0.1, 0.0), top, Color(1.0, 0.85, 0.7, 0.9), 0.05, lead, 0.18)
			CombatWord.pop("天降", ground + Vector3(0.0, 2.2, 0.0), WARN.lightened(0.15), 0.8)
			Sfx.play("fj_warn", -3.0, 1.0)
		var tw := mk.create_tween()
		tw.set_parallel(true)
		tw.tween_property(m, "shader_parameter/open", 1.0, 0.12)
		tw.tween_property(m, "shader_parameter/pulse", 0.05, lead + 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(m, "shader_parameter/alpha", 0.0, 0.25).set_delay(lead + 0.2)
		tw.chain().tween_callback(mk.queue_free)


## 落地溅开
static func splash(pos: Vector3, radius: float, spell: String) -> void:
	if not ok():
		return
	var p := pal(spell)
	var col: Color = p["col"]
	QiFx.wave(pos + Vector3(0.0, 0.12, 0.0), radius * 1.15, col, 0.4, false, 0.045)
	CgFx.needles(pos + Vector3(0.0, 0.1, 0.0), Vector3.UP, 2, col, false, radius * 0.9, 0.34, 0.07, 14)
	if spell == "ice":
		frost(pos, radius * 0.8, 0.9)
		fragments(pos + Vector3(0.0, 0.3, 0.0), "ice", 4 if Vfx.lite else 7, 7.0, 0.32, Vector3.UP * 0.6, 0.45)
	else:
		CgFx.needles(pos, Vector3.UP, 3, col, false, radius * 1.3, 0.3, 0.08, 9)
		Vfx.dust(pos, 6, 3.5, 0.9)


# ------------------------------------------------------------------ 预热

## 新着色器 / 材质组合各摆一次（载入时的预热用；返回要摆出来的节点，调用方负责放到镜头里再删）
static func warm_nodes() -> Array:
	var out: Array = []
	for sp: String in ["sword", "ice"]:
		out.append(body(sp))
	var r := MeshInstance3D.new()
	r.mesh = FjMesh.quad()
	var rm := ShaderMaterial.new()
	rm.shader = RUNE
	r.material_override = rm
	out.append(r)
	var f := MeshInstance3D.new()
	f.mesh = FjMesh.quad()
	var fm := ShaderMaterial.new()
	fm.shader = FROST
	fm.set_shader_parameter("noise_tex", MeshLib.noise_tex())
	f.material_override = fm
	out.append(f)
	var c := MeshInstance3D.new()
	c.mesh = FjMesh.spike_cluster(9, 0)
	c.material_override = ice_mat()
	out.append(c)
	var b := MeshInstance3D.new()
	b.mesh = FjMesh.ice_block()
	b.material_override = ice_mat(0.5, 0.36)
	out.append(b)
	return out


# ------------------------------------------------------------------ 神通

## 神通出手：盘口后面再亮一面大一圈的金线法阵 + 往外荡一圈
static func art_cast(pos: Vector3, dir: Vector3, spell: String) -> void:
	if not ok():
		return
	rune_flash(pos - dir * 0.2, -dir, 1.25, spell, 0.32, {"line": Color(1.0, 0.92, 0.66), "fill": 0.28, "turn": 2.4})
	CgFx.ring_warp(pos, dir, 2.2, GOLD, 0.4, 0.05)
	Vfx.glint(pos, Color(1.0, 0.95, 0.75), 1.5)


## 天剑落地：一地金线法阵 + 两层往外荡的波 + 冲天的针 + 扬尘
static func quake_fx(pos: Vector3, radius: float, spell: String) -> void:
	if not ok():
		return
	var col: Color = pal(spell)["col"]
	rune_flash(pos + Vector3(0.0, 0.1, 0.0), Vector3.UP, radius, spell, 0.5, {"line": Color(1.0, 0.92, 0.66), "fill": 0.3, "turn": 1.2, "prio": 1})
	QiFx.wave(pos + Vector3(0.0, 0.15, 0.0), radius * 1.5, col, 0.55, false, 0.06)
	QiFx.wave(pos + Vector3(0.0, 0.2, 0.0), radius * 0.9, GOLD, 0.4, false, 0.05, 0.08)
	CgFx.needles(pos, Vector3.UP, 0, col, false, radius * 1.6, 0.5, 0.14, 20)
	CgFx.needles(pos + Vector3(0.0, 0.1, 0.0), Vector3.UP, 2, col, false, radius * 1.3, 0.42, 0.1, 18)
	Vfx.shockwave(pos + Vector3(0.0, 0.6, 0.0), Vector3.UP, col, 1.4)
	Vfx.dust(pos, 10 if Vfx.lite else 16, 6.5, 1.5)


# ------------------------------------------------------------------ 对撞

## 一道法术被撞碎：顺着被推的方向迸几片本体碎片
static func clash_shards(at: Vector3, spell: String, push: Vector3, k: float) -> void:
	if not ok():
		return
	var d := -push.normalized() if push.length_squared() > 1e-6 else Vector3.UP
	fragments(at, spell, 3 if Vfx.lite else 5, 7.0 * k, (0.3 if spell == "sword" else 0.28) * k, d * 0.6, 0.38)


## 被冻住的飞剑：裹着冰壳翻着坠地，砸碎
static func frozen_drop(xf: Transform3D, mesh: Mesh, floor_y: float) -> void:
	if not ok():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = ice_mat(0.7)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = xf
	var p0 := xf.origin
	var fall := 2.6
	if floor_y > -1e5:
		fall = clampf(p0.y - floor_y - 0.2, 0.6, 5.0)
	var dur := 0.25 + 0.08 * fall
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_position", p0 + Vector3(randf_range(-0.6, 0.6), -fall, randf_range(-0.6, 0.6)), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(mi, "rotation", mi.rotation + Vector3(randf_range(2.0, 4.0), randf_range(-2, 2), randf_range(-3, 3)), dur)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(mi):
			fragments(mi.global_position, "ice", 4 if Vfx.lite else 6, 6.0, 0.3, Vector3.UP * 0.6, 0.4)
			mi.queue_free())
	Vfx.glint(p0, pal("ice")["hi"] as Color, 0.9)


# ------------------------------------------------------------------ 凝神

const FOCUS_COL := Color(0.86, 0.95, 1.0)

## 凝神的「聚灵环」：套在飞行物腰上的一圈小法阵（淡青白的线、法术本色的辉），跟着它一路转。
## 只建不进树（飞行物自己挂、自己摆）；meta "mat"。这是凝神唯一看得见的样子：装了它，法术身上就多一道环。
static func halo_ring(spell: String) -> MeshInstance3D:
	var p := pal(spell)
	var m := ShaderMaterial.new()
	m.shader = RUNE
	m.render_priority = 2
	m.set_shader_parameter("col_line", FOCUS_COL)
	m.set_shader_parameter("col_glow", (p["col"] as Color).lerp(FOCUS_COL, 0.4))
	m.set_shader_parameter("col_ink", INK)
	m.set_shader_parameter("alpha", 0.95)
	m.set_shader_parameter("open", 1.0)
	m.set_shader_parameter("spin", randf() * TAU)
	m.set_shader_parameter("spin_in", 0.0)
	m.set_shader_parameter("taiji", 0.0)
	m.set_shader_parameter("hole", 0.0)
	m.set_shader_parameter("fill", 0.0)
	m.set_shader_parameter("pulse", -1.0)
	m.set_shader_parameter("flare", 0.35)
	m.set_shader_parameter("lit_n", 8.0)
	var mi := MeshInstance3D.new()
	mi.mesh = FjMesh.quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("mat", m)
	return mi


## 凝神出手：盘口一圈淡青的环往里一收（收气凝神），不迸针、不炸
static func focus_cast(pos: Vector3, dir: Vector3, spell: String, k := 1.0) -> void:
	if not ok():
		return
	# 环的大小不跟化巨走（大了会把人整个罩住）
	var mk := rune(pos + dir * 0.15, -dir, 0.95 * minf(k, 1.15), spell, {"taiji": 0.0, "fill": 0.0, "line": FOCUS_COL, "pulse": 0.95, "alpha": 0.8, "prio": 3})
	var m: ShaderMaterial = mk.get_meta("mat")
	var tw := mk.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "shader_parameter/pulse", 0.02, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(mk, "scale", mk.scale * 0.45, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(m, "shader_parameter/alpha", 0.0, 0.1).set_delay(0.16)
	tw.chain().tween_callback(mk.queue_free)
	Vfx.glint(pos, FOCUS_COL, 0.55 * k)


# ------------------------------------------------------------------ 第二批修饰的画面

## 折光：从这个目标折向下一个的那一下 —— 一道又细又亮的直线 + 折点上一圈
static func hop_fx(from: Vector3, to: Vector3, spell: String) -> void:
	if not ok():
		return
	var p := pal(spell)
	var d := to - from
	var l := d.length()
	if l < 0.3:
		return
	Vfx._stroke(from, to, (p["dark"] as Color).lerp(p["col"] as Color, 0.4), 0.3, 0.05, 0.16)
	Vfx._stroke(from, to, p["hi"] as Color, 0.1, 0.04, 0.14)
	CgFx.ring_warp(from, d / l, 0.9, p["col"] as Color, 0.26, 0.04)
	Vfx.glint(from, p["hi"] as Color, 0.8)


## 引雷：天上一道雷劈到落点 + 地上一圈电芒
static func thunder_fx(at: Vector3, radius: float) -> void:
	if not ok():
		return
	var col := Color(0.78, 0.7, 1.0)
	var top := at + Vector3(randf_range(-2.0, 2.0), 15.0, randf_range(-2.0, 2.0))
	# 三笔：墨紫的粗底（亮地面上靠它）+ 紫电 + 白芯
	Vfx.lightning(top, at, Color(0.16, 0.08, 0.34), 0.62, 0.26, 7)
	Vfx.lightning(top, at, col, 0.36, 0.26, 7)
	Vfx.lightning(top + Vector3(0.3, 0.0, -0.2), at, Color(1.0, 0.98, 1.0), 0.14, 0.22, 7)
	Vfx.flash_light(at + Vector3(0.0, 1.5, 0.0), col, 2.2, 9.0, 0.2)
	Vfx.thunder(at, col, 0.9)
	CgFx.needles(at + Vector3(0.0, 0.15, 0.0), Vector3.UP, 2, col, false, radius, 0.3, 0.07, 12)
	QiFx.wave(at + Vector3(0.0, 0.12, 0.0), radius * 1.1, col, 0.35, false, 0.045)
