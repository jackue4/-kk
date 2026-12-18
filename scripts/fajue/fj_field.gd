extends Node3D
## 法诀 · 驻阵：飞行物打到哪、就在哪留下一面转着的八卦阵，停几秒，每半秒割 / 冻一次阵里的敌人。
##   飞剑 = 剑冢：一柄柄飞剑从天上落下来，分散着斜插在阵里（阵心那柄最大），每一跳其中两柄亮起、剑气冲起、剑光在两柄之间掠过；
##     收阵时一柄接一柄拔起来化掉。（2026-12-01 用户：「飞剑驻的功法，我希望是飞剑分散的插到地上，这样效果更好看」）
##   玄冰锥 = 冰刺阵：一簇冰刺从阵里顶出来 + 一地白霜，每一跳叠寒意。
## 落点离地近就贴地，在半空就悬在那儿。故意不写 class_name。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjChill := preload("res://scripts/fajue/fj_chill.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const FjClash := preload("res://scripts/fajue/fj_clash.gd")
const Sfx := preload("res://scripts/sfx.gd")

const TICK := 0.5
const LIFE := 3.0
const DMG_SWORD := 0.25      # 实测后从 0.3 压下来：木人不动，剑冢是最省灵力的单体输出
const DMG_ICE := 0.2

var ctx: RefCounted
var spec: Dictionary = {}
var grounded := true

var _spell := "sword"
var _t := 0.0
var _life := LIFE
var _r := 2.7
var _tick := 0.2
var _n := 0
var _rune: MeshInstance3D
var _rmat: ShaderMaterial
var _body: MeshInstance3D
var _blades: Array = []      # 插在阵里的每一柄：{mi, mat, tip（剑尖朝向）, foot（入地点，本地坐标）, land（几秒后落下）, down（落定了没）}
var _spikes: MeshInstance3D
var _ang := 0.0
var _done := false
var _k := 1.0
## 拦弹幕的耐久（重量）：剑冢 2.4 × 驻阵层数 × 体型²，冰刺阵 3.0 ×……；敌方弹幕飞进阵里拦一道扣一道，扣完阵破
var ward := 0.0
var ward_max := 0.0
var cuts := 0


func _ready() -> void:
	_spell = str(spec["spell"])
	var lv := int(spec["linger"])
	_k = sqrt(float(spec["scale"]))
	var ext := float(int(spec.get("extend", 0)))       # 绵延：阵更久、更大
	_life = float(spec.get("field_life", minf(LIFE * float(lv), 9.0))) * pow(1.6, ext)
	_r = 2.7 * _k * (1.0 + 0.12 * float(lv - 1)) * float(spec.get("field_k", 1.0)) * pow(1.2, ext)
	ward = (2.4 if _spell == "sword" else 3.0) * float(lv) * _k * _k * pow(1.3, ext)
	ward_max = ward
	FjClash.add_field(self)
	var pos := global_position
	_rune = FjFx.rune(pos + Vector3(0.0, 0.09, 0.0), Vector3.UP, _r, _spell,
			{"taiji": 1.0 if _spell == "sword" else 0.0, "fill": 0.34, "open": 0.0, "prio": 1})
	_rmat = _rune.get_meta("mat")
	var tw := _rune.create_tween()
	tw.tween_property(_rmat, "shader_parameter/open", 1.0, 0.22)
	if _spell == "sword":
		_plant_swords(lv)
		ctx.call("sfx", "sword_array", -8.0, 1.2)
	else:
		_spikes = FjFx.spikes(pos, _r * 0.8, 13 if not bool(ctx.call("lite")) else 9)
		if grounded:
			FjFx.frost(pos, _r, _life)
		ctx.call("sfx", "frost_wave", -7.0, 1.1)
	if bool(spec.get("field_freeze", false)):
		_freeze_all.call_deferred()


## 玄冰狱：落成的那一下，阵里的全冻住
func _freeze_all() -> void:
	if ctx == null or bool(ctx.get("ghost")):
		return
	var col: Color = FjFx.pal(_spell)["col"]
	FjFx.freeze_fx(global_position + Vector3(0.0, 1.0, 0.0), grounded)
	for e: Node3D in (ctx.call("targets") as Array):
		var ec: Vector3 = ctx.call("aim_of", e)
		if Vector2(ec.x - global_position.x, ec.z - global_position.z).length() > _r + float(ctx.call("body_r", e)):
			continue
		if FjChill.is_frozen(e):
			continue
		var ft := FjChill.freeze_t(e)
		var info := {"dmg": 0.0, "dir": Vector3.UP, "kb": 0.0, "stun": ft, "freeze": ft,
				"pstun": ft, "heavy": false, "contact": ec, "col": col, "fj": true}
		if FjChill.force_freeze(e):
			ctx.call("hit", e, info)


func _exit_tree() -> void:
	FjClash.remove_field(self)
	if is_instance_valid(_rune):
		_rune.queue_free()
	if is_instance_valid(_spikes):
		_spikes.queue_free()


## 剑冢：阵心一柄大的，其余按黄金角撒开、大小不一、各往外歪一点，一柄接一柄落下来
func _plant_swords(lv: int) -> void:
	var lite := bool(ctx.call("lite"))
	var n := (6 if lite else 9) + 2 * (lv - 1)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in n:
		var main := i == 0
		var a := 2.39996 * float(i) + rng.randf() * 0.7
		var rr := 0.0 if main else _r * 0.88 * sqrt((float(i) + 0.2) / float(n))
		var foot := Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		var k := (1.0 if main else rng.randf_range(0.5, 0.8)) * _k
		var b := FjFx.body("sword", k)
		add_child(b)
		var s := b.scale.x
		# 剑尖朝下、往外（或随便哪边）歪一个角度：一地的剑不能都立得笔直
		var la := a + rng.randf_range(-0.9, 0.9)
		var tilt := 0.08 if main else rng.randf_range(0.16, 0.5)
		var tip := (Vector3.DOWN + Vector3(cos(la), 0.0, sin(la)) * tilt).normalized()
		var up := Vector3.FORWARD if absf(tip.z) < 0.9 else Vector3.RIGHT
		b.basis = (Basis.looking_at(tip, up) * Basis(Vector3(0, 0, 1), rng.randf() * TAU)).scaled(Vector3.ONE * s)
		b.visible = false
		_blades.append({"mi": b, "mat": b.get_meta("mat"), "tip": tip, "foot": foot, "s": s,
				"land": 0.0 if main else 0.1 + 0.05 * float(i), "down": false})


## 这一柄插稳以后身子（网格原点）在哪：剑尖在原点前面 1.4 个身长处，入地三成
func _rest_pos(e: Dictionary) -> Vector3:
	var s := float(e["s"])
	return (e["foot"] as Vector3) - (e["tip"] as Vector3) * (1.4 * s - 0.42 * s)


func _tick_swords() -> void:
	for e: Dictionary in _blades:
		var mi: MeshInstance3D = e["mi"]
		if not is_instance_valid(mi):
			continue
		var lt := _t - float(e["land"])
		if lt < 0.0 or bool(e["down"]):
			continue
		var rest := _rest_pos(e)
		var u := clampf(lt / 0.1, 0.0, 1.0)
		mi.visible = true
		mi.position = rest - (e["tip"] as Vector3) * 9.0 * (1.0 - u * u)
		(e["mat"] as ShaderMaterial).set_shader_parameter("glow", 1.0 - u * 0.4)
		if u >= 1.0:
			e["down"] = true
			_land_fx(e)


## 插进地里的那一下
func _land_fx(e: Dictionary) -> void:
	var mat: ShaderMaterial = e["mat"]
	var mi: MeshInstance3D = e["mi"]
	var tw := mi.create_tween()
	tw.tween_property(mat, "shader_parameter/glow", 0.0, 0.35)
	if not FjFx.ok():
		return
	var at := global_position + (e["foot"] as Vector3)
	var col: Color = FjFx.pal(_spell)["col"]
	var big := float(e["s"]) > 1.2 * _k
	CgFx.needles(at + Vector3(0.0, 0.08, 0.0), Vector3.UP, 2, col, false, (1.5 if big else 0.9) * _k, 0.24, 0.05, 8 if big else 5)
	Vfx.glint(at + Vector3(0.0, 0.3, 0.0), FjFx.pal(_spell)["hi"] as Color, 0.9 if big else 0.5)
	if grounded and (big or not bool(ctx.call("lite"))):
		Vfx.dust(at, 3 if not big else 6, 2.2, 0.6)
	if big:
		ctx.call("trauma", 0.1)
	ctx.call("sfx", "blade_cut", -13.0 if not big else -8.0, randf_range(0.8, 1.0))


func _process(dt: float) -> void:
	if _done:
		return
	dt = minf(dt, 1.0 / 30.0)
	_t += dt
	if ctx == null or not bool(ctx.call("ok")):
		queue_free()
		return
	if _rmat != null:
		_rmat.set_shader_parameter("spin", _t * 0.9)
		_rmat.set_shader_parameter("spin_in", -_t * 2.2)
		_rmat.set_shader_parameter("flare", maxf(float(_rmat.get_shader_parameter("flare")) - dt * 3.0, 0.0))
	if not bool(ctx.get("quiet")):
		Sfx.loop_at("fj_field", "mag_field_loop", global_position, -10.0, 1.0, 10.0, 60.0)
	_tick_swords()
	_tick -= dt
	if _tick <= 0.0:
		_tick = TICK
		_pulse()
	if _t >= _life:
		_end()


func _pulse() -> void:
	_n += 1
	var c := global_position + Vector3(0.0, 0.95, 0.0)
	var col: Color = FjFx.pal(_spell)["col"]
	if _rmat != null:
		_rmat.set_shader_parameter("flare", 0.8)
	if FjFx.ok():
		if _spell == "sword":
			var down: Array = []
			for e: Dictionary in _blades:
				if bool(e["down"]) and is_instance_valid(e["mi"]):
					down.append(e)
			if down.size() >= 2:
				down.shuffle()
				var pa := global_position + ((down[0] as Dictionary)["foot"] as Vector3)
				var pb := global_position + ((down[1] as Dictionary)["foot"] as Vector3)
				for e: Dictionary in [down[0], down[1]]:
					var mat: ShaderMaterial = e["mat"]
					mat.set_shader_parameter("glow", 1.0)
					var tw := (e["mi"] as Node).create_tween()
					tw.tween_property(mat, "shader_parameter/glow", 0.0, 0.3)
					CgFx.needles(global_position + (e["foot"] as Vector3) + Vector3(0.0, 0.3, 0.0), Vector3.UP, 3, col, false, 2.6 * _k, 0.26, 0.06, 6)
				# 两柄之间掠过一道剑光（割的就是这一下）
				var mid := (pa + pb) * 0.5 + Vector3(0.0, 0.9, 0.0)
				var d := pb - pa
				if d.length_squared() > 0.04:
					CgFx.cut(mid, d.normalized(), d.length() + 1.6, col, false, 0.04, 0.8)
		else:
			CgFx.needles(global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP, 2, col, false, _r * 0.85, 0.3, 0.06, 10)
	if bool(ctx.get("ghost")):
		return
	var hits := 0
	for e: Node3D in (ctx.call("targets") as Array):
		var ec: Vector3 = ctx.call("aim_of", e)
		var d := Vector2(ec.x - global_position.x, ec.z - global_position.z).length()
		if d > _r + float(ctx.call("body_r", e)) or absf(ec.y - c.y) > 3.4 * _k:
			continue
		var away := ec - global_position
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 1e-4 else Vector3.FORWARD
		var u := DMG_SWORD if _spell == "sword" else DMG_ICE
		var info := {"dmg": float(ctx.call("base")) * float(spec["dmg"]) / maxf(float(spec["scale"]), 1.0) * u * _k * _k,
				"dir": away, "kb": 0.6, "stun": 0.16, "heavy": false, "contact": ec, "col": col}
		if FjChill.is_duelist(e):
			# 斗法：阵里的持续伤害只扣血、不打断（每半秒一次硬直 = 一面阵把人定死到自动脱身，组合矩阵里玄冰狱连控 3.2 秒）
			info["chip"] = true
			info["stun"] = 0.0
			info["kb"] = 0.0
		var fz := _spell == "ice" and _n % 2 == 0 and FjChill.would_freeze(e, 1)
		if fz:
			var ft2 := FjChill.freeze_t(e)
			info["stun"] = ft2
			info["freeze"] = ft2
			info["pstun"] = ft2
			info["kb"] = 0.0
		if int(ctx.call("hit", e, info)) == 0:
			hits += 1
			if int(spec.get("venom", 0)) > 0:
				(load("res://scripts/fajue/fj_elem.gd") as GDScript).call("add_poison", ctx, e, 1)
			if _spell == "ice" and _n % 2 == 0:
				FjChill.add(e, 1)
			elif _spell == "sword" and FjChill.is_frozen(e):
				FjChill.shatter(e, away)
	if hits > 0:
		ctx.call("sfx", "blade_cut" if _spell == "sword" else "ice_spike", -11.0, 1.2)


func _end() -> void:
	_done = true
	if is_instance_valid(_spikes):
		FjFx.spikes_break(_spikes)
		_spikes = null
		ctx.call("sfx", "ice_shatter", -10.0, 1.1)
	var tw := create_tween()
	tw.set_parallel(true)
	if _rmat != null:
		tw.tween_property(_rmat, "shader_parameter/alpha", 0.0, 0.28)
	# 收阵：一柄接一柄拔起来，往上一窜化掉
	var i := 0
	for e: Dictionary in _blades:
		var mi: MeshInstance3D = e["mi"]
		if not is_instance_valid(mi) or not mi.visible:
			continue
		var out := mi.position - (e["tip"] as Vector3) * 5.0
		var dl := 0.035 * float(i)
		tw.tween_property(mi, "position", out, 0.2).set_delay(dl).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
		tw.tween_property(e["mat"] as ShaderMaterial, "shader_parameter/fade", 0.0, 0.16).set_delay(dl + 0.06)
		i += 1
	tw.chain().tween_callback(queue_free)



# ------------------------------------------------------------------ 拦弹幕（fj_clash.gd 每帧问）

func team() -> int:
	return int(ctx.get("team")) if ctx != null else -1


## 还拦不拦（阵在、耐久没扣完）
func guarding() -> bool:
	return not _done and ward > 0.0 and _t > 0.12


## 这一点在不在阵里：贴地的阵 = 圆柱（阵面往上 3 米多），半空的阵 = 球
func covers(p: Vector3, born := Vector3.INF) -> bool:
	var c := global_position
	if born != Vector3.INF and _inside(born, c):
		return false      # 在阵里放出来的不拦（阵插在对面脚下时，别把他的出手口堵死）
	return _inside(p, c)


func _inside(p: Vector3, c: Vector3) -> bool:
	if grounded:
		if p.y < c.y - 0.6 or p.y > c.y + 4.4 * _k + 1.6:      # 剑冢 / 冰刺阵往上管 6 米：从身后打过来的弧线弹幕也拦得住
			return false
		return Vector2(p.x - c.x, p.z - c.z).length() <= _r
	return p.distance_to(c) <= _r


## 一道敌方弹幕飞进来了：剑冢 = 最近的一柄剑亮起、剑气斩过去；冰刺阵 = 冻住（剑坠地、冰碎掉）。重过剩下的耐久就只削它一截、阵破
func intercept(p: Node3D) -> void:
	var w := float(p.call("weight"))
	var at := p.global_position
	cuts += 1
	if FjFx.ok():
		if _spell == "sword":
			var best: Dictionary = {}
			var bd := INF
			for e: Dictionary in _blades:
				if not bool(e["down"]) or not is_instance_valid(e["mi"]):
					continue
				var d := (global_position + (e["foot"] as Vector3)).distance_to(at)
				if d < bd:
					bd = d
					best = e
			var from := global_position + Vector3(0.0, 1.0, 0.0)
			if not best.is_empty():
				from = global_position + (best["foot"] as Vector3) + Vector3(0.0, 1.1 * _k, 0.0)
				var mat: ShaderMaterial = best["mat"]
				mat.set_shader_parameter("glow", 1.0)
				var tw := (best["mi"] as Node).create_tween()
				tw.tween_property(mat, "shader_parameter/glow", 0.0, 0.3)
			var col: Color = FjFx.pal("sword")["col"]
			var dir := at - from
			CgFx.cut(from.lerp(at, 0.5), dir.normalized() if dir.length_squared() > 1e-4 else Vector3.UP, dir.length() + 1.2, col, false, 0.04, 1.0)
			CgFx.needles(at, -dir.normalized() if dir.length_squared() > 1e-4 else Vector3.UP, 3, col, false, 1.6, 0.22, 0.05, 6)
			Sfx.play("fj_cut", -6.0, randf_range(0.95, 1.15))
		else:
			Vfx.glint(at, FjFx.pal("ice")["hi"] as Color, 0.8)
			CgFx.needles(at, Vector3.UP, 1, FjFx.pal("ice")["col"] as Color, false, 1.4, 0.24, 0.05, 6)
			Sfx.play("fj_ice_clash", -8.0, randf_range(1.05, 1.2))
		if _rmat != null:
			_rmat.set_shader_parameter("flare", 0.9)
	if w <= ward:
		ward -= w
		if _spell == "ice" and str(p.call("spell")) == "sword":
			p.call("clash_freeze_drop", at)
		else:
			p.call("clash_break", at, at - global_position)
	else:
		p.call("clash_weaken", ward * 0.85, at)
		ward = 0.0
	if ward <= 0.0:
		_shatter_ward()


## 耐久扣完：阵破（法阵一裂、剑全拔起 / 冰刺全碎）
func _shatter_ward() -> void:
	if _done:
		return
	if FjFx.ok():
		var col: Color = FjFx.pal(_spell)["col"]
		CgFx.ring_warp(global_position + Vector3(0.0, 0.6, 0.0), Vector3.UP, _r * 1.1, col, 0.4, 0.05)
		Vfx.glint(global_position + Vector3(0.0, 1.0, 0.0), Color.WHITE, 1.2)
	Sfx.play("fj_clash_big", -6.0, 1.2)
	_end()
