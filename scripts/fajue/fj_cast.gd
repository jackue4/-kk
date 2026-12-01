extends RefCounted
## 法诀 · 出手：把一道法术（spec）变成一批飞行物放出去；联机时别人机器上的回放也走这里（HeroFx.KITS 里登记了 160 ~ 189 号）。
## 故意不写 class_name。

const FjProj := preload("res://scripts/fajue/fj_proj.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjCtx := preload("res://scripts/fajue/fj_ctx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjArray := preload("res://scripts/fajue/fj_array.gd")
const CombatWord := preload("res://scripts/combat_word.gd")
const FjLink := preload("res://scripts/fajue/fj_link.gd")

const FX_CAST := 160      # pos = 盘口，dir = 出手方向，roll = 法术编码
const FX_SKY := 161       # 天降：dir = 落点（世界坐标）
const FX_STATE := 162     # 读诀：诀盘状态（roll = FjPeers.encode_state）
const FX_GUARD := 163     # 破法：pos = 挡下 / 弹回的地方，roll 0 = 挡、1 = 弹反（放这道的那一方把自己那道收掉）


## 放一道。origin = 盘口；aim = 方向（单位向量）；target 可空。opts：side ±1（回旋往哪边绕）、aim_pt（天降落点）、quiet（不出盘口特效）
static func fire(ctx: RefCounted, spec: Dictionary, origin: Vector3, aim: Vector3, target: Node3D, opts := {}) -> Array:
	var out: Array = []
	if not bool(ctx.call("ok")):
		return out
	var n := int(spec["count"])
	var spell := str(spec["spell"])
	var flat := Vector3(aim.x, 0.0, aim.z)
	var right := (flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD).cross(Vector3.UP).normalized()
	var k := sqrt(float(spec["scale"]))
	var step := 8.0 if n <= 3 else 4.5
	if int(spec["seek"]) > 0:
		step *= 2.4          # 追魂：先大大地散开，再各自拐回来
	var side0 := float(opts.get("side", 1.0))
	# 一化三：目标身边还有别人就一人一道，只有它一个就全打它（各走各的弧，最后会到一处）
	var near: Array = []
	if n > 1 and target != null and is_instance_valid(target):
		var tc: Vector3 = ctx.call("aim_of", target)
		var rest: Array = []
		for e: Node3D in (ctx.call("targets") as Array):
			if e == target:
				continue
			var dd: float = (ctx.call("aim_of", e) as Vector3).distance_to(tc)
			if dd <= 9.0:
				rest.append([dd, e])
		rest.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		near.append(target)
		for r: Array in rest:
			if near.size() >= mini(n, 3):
				break
			near.append(r[1])
	# 万剑归宗：身后一把伞形剑阵（fj_array.gd）—— 飞剑一对接一对去它那儿各就各位，拼齐了再放。心法「回响」再放的那一批排到外面一层
	var rig: Node3D = null
	if bool(spec.get("array", false)) and n > 1:
		rig = FjArray.new()
		rig.set("ctx", ctx)
		rig.set("aim", aim)
		rig.set("count", n)
		rig.set("spell", spell)
		rig.set("layer", 1 if bool(spec.get("x_echo", false)) else 0)
		Vfx.root.add_child(rig)
	for i in n:
		var fan := (float(i) / float(n - 1)) * 2.0 - 1.0 if n > 1 else 0.0
		var ang := deg_to_rad(fan * step * float(n - 1) * 0.5)
		var d := aim.rotated(Vector3.UP, -ang) if absf(aim.y) < 0.95 else aim.rotated(right, ang)
		if n > 3:
			d = (d + Vector3.UP * 0.05 * sin(float(i) * 2.1)).normalized()
		var needle := bool(spec.get("needle", false))
		if needle:
			d = aim      # 冰魄神针：五枚并排，一线直穿
		var tgt := target
		if near.size() > 1:
			# 中间那道打主目标，两边的分给旁边的人
			var order := [0, 1, 2] if n <= 3 else [0, 1, 2, 1, 0, 2, 1, 2, 0]
			var mid := (n - 1) >> 1
			var slot := 0 if i == mid else (1 + ((i if i < mid else i - 1) % 2))
			if n > 3:
				slot = int(order[i % order.size()])
			tgt = near[slot % near.size()]
			var to: Vector3 = (ctx.call("aim_of", tgt) as Vector3) - origin
			if to.length_squared() > 0.25:
				d = to.normalized()
		var p: Node3D = FjProj.new()
		p.set("ctx", ctx)
		p.set("spec", spec)
		p.set("idx", i)
		p.set("count", n)
		p.set("aim", d)
		p.set("target", tgt)
		p.set("fan", fan)
		p.set("spread", near.size() <= 1)
		p.set("side", side0 * (1.0 if i % 2 == 0 else -1.0))
		if rig != null:
			p.set("rig", rig)
		if bool(opts.get("straight", false)):
			p.set("straight", true)
		if opts.has("aim_pt"):
			p.set("has_pt", true)
			p.set("aim_pt", opts["aim_pt"])
		if int(spec["boomer"]) > 0:
			p.set("refund", float(spec["mp"]) * 0.2 / float(n))
		# 先摆好位置再进树：飞行物的 _ready 里就要用出发点排路线
		var off := right * fan * (1.1 if needle else 0.4 * k)
		p.position = Vfx.root.to_local(origin + off + d * 0.3)
		Vfx.root.add_child(p)
		out.append(p)
	# 牵丝：这一批和「上一道放出去、还在飞的法术」之间，以及这一批相邻两道之间，各牵一根丝
	if int(spec.get("thread", 0)) > 0 and not out.is_empty():
		var nodes: Array = []
		var prev: Variant = ctx.get("last_proj")
		if prev is WeakRef and (prev as WeakRef).get_ref() != null:
			nodes.append((prev as WeakRef).get_ref())
		nodes.append_array(out)
		for li in nodes.size() - 1:
			FjLink.make(ctx, spec, nodes[li] as Node3D, nodes[li + 1] as Node3D)
	if not out.is_empty():
		ctx.set("last_proj", weakref(out[out.size() - 1]))
	if not bool(opts.get("quiet", false)):
		var up_only := int(spec["sky"]) > 0 and int(spec["orbit"]) == 0
		FjFx.muzzle(origin, Vector3.UP if up_only else aim, spell, k, int(spec["swift"]) > 0)
		_cast_sfx(ctx, spec)
		if int(spec["focus"]) > 0:
			FjFx.focus_cast(origin, aim, spell, k)
		var art := str(spec.get("art", ""))
		if art != "" and not bool(spec.get("x_echo", false)):
			# 神通：盘口一面金线大阵 + 题字（不切镜头、不闪屏）
			FjFx.art_cast(origin, aim, spell)
			ctx.call("sfx", "sword_array" if spell == "sword" else "frost_wave", -3.0, 0.85)
			ctx.call("punch", 2.5)
			if not bool(ctx.get("ghost")) and ctx.get("stage") == null:      # 试诀台上不冒（界面上已经写着名字）
				CombatWord.pop(FjArts.name_of(art), origin + Vector3(0.0, 2.7, 0.0), FjArts.GOLD, 0.8)      # 题在头顶上方，不挡前面的目标
	return out


static func _cast_sfx(ctx: RefCounted, spec: Dictionary) -> void:
	var giant := int(spec["giant"]) > 0
	if str(spec["spell"]) == "ice":
		ctx.call("sfx", "ice_form" if giant else "ice_spike", -5.0 if giant else -8.0, 0.82 if giant else randf_range(1.05, 1.2))
	else:
		ctx.call("sfx", "swing_heavy" if giant else "skill_sword", -4.0 if giant else -8.0, 0.85 if giant else randf_range(1.08, 1.25))
	if int(spec["swift"]) > 0:
		ctx.call("sfx", "dodge", -9.0, 1.3)


## 一道从别人那边飞来的画面算哪个阵营：离出手点最近的那个联机木偶是敌人（在 air_foes 组）= 1，是队友 = 0；找不到人当敌人
static func ghost_team(at: Vector3) -> int:
	var tree := Vfx.root.get_tree()
	var best: Node3D = null
	var bd := 8.0
	for n: Node in tree.get_nodes_in_group("remote_players"):
		var r := n as Node3D
		if r == null:
			continue
		var d := r.global_position.distance_to(at)
		if d < bd:
			bd = d
			best = r
	if best == null:
		return 1
	return 1 if best.is_in_group("air_foes") else 0


## 别人放的（net.gd 的 _hero_fx → HeroFx.remote → 这里）：只画不结算
static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not HeroFx.ok():
		return
	if kind == FX_STATE:
		(load("res://scripts/fajue/fj_peers.gd") as GDScript).call("on_state", pos, dir, int(roundf(roll)))
		return
	if kind == FX_GUARD:
		(load("res://scripts/fajue/fj_guard.gd") as GDScript).call("on_remote_guard", pos, int(roundf(roll)))
		return
	if kind != FX_CAST and kind != FX_SKY:
		return
	(load("res://scripts/fajue/fj_peers.gd") as GDScript).call("on_cast", pos, dir)
	var ctx := FjCtx.for_ghost(pos, ghost_team(pos))
	var spec := FjDefs.decode(int(roundf(roll)))
	var aim := dir
	var opts := {}
	if kind == FX_SKY:
		opts["aim_pt"] = dir
		aim = dir - pos
		aim.y = 0.0
	aim = aim.normalized() if aim.length_squared() > 1e-6 else Vector3.FORWARD
	# 目标在对面机器上是谁不知道：挑一个顺着出手方向最近的（多半是本机主角）。路线（弧往哪拱、落点）按它算，和对面那道真的对得上
	var target: Node3D = null
	var best := 0.6
	for e: Node3D in (ctx.call("targets") as Array):
		var to: Vector3 = (ctx.call("aim_of", e) as Vector3) - pos
		var dist := to.length()
		if dist < 2.0 or dist > 50.0:
			continue
		var c := to.normalized().dot(aim)
		if c > best:
			best = c
			target = e
	fire(ctx, spec, pos, aim, target, opts)


## 载入预热（hero_fx.warm 对 KITS 里的脚本自动调）：法诀的几个新着色器 / 材质各摆一次，免得头一回放法术时现编卡一下
static func warm_nodes() -> Array:
	return FjFx.warm_nodes()
