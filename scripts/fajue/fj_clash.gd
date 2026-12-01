extends Node
## 法诀 · 对撞（斗法的核心）：两边的法术在半路撞上就当场分高下 —— 弹幕互丢、拿法术挡法术。
## 全场一个（挂在 Vfx.root 下，名 "FjClash"），飞行物进树时登记、走时注销；每帧在所有飞行物挪完之后，
## 按「这一帧各自从哪到哪」算两两最近的距离（相对运动的线段求最近点，快的也漏不掉），碰上了就结算。
## 只撞「不同阵营」的：本机主角和队友的是 0 阵营，敌方（AI 陪练 / 敌对的真人那边飞来的画面）是 1 阵营。
## 结算规则（重量 = 法术底重 × 伤害比例 × √体型，见 fj_proj.weight()）：
##   · 两边差不多重（轻的 ≥ 重的七成二）→ 同归于尽，迸一把火星；
##   · 一重一轻 → 轻的碎，重的扣掉轻的八成五重量接着飞（伤害跟着按比例降）；
##   · 冰撞剑：冰够重（≥ 剑的七成）就把剑冻住、剑带着冰壳坠地，冰扣六成剑重接着飞；剑重得多就斩碎冰；
##   · 带穿云的：重量够（≥ 对面一半）就穿过去，只扣一次穿透、少扣重量；
##   · 神通（剑轮这种）打底更重、轻的撞上来只掉一点重量，像一面会走的盾。
## 各机各自判（和苍鸿刀光对冲同一个做法）：本机的真法术撞上对面飞来的画面 → 本机的那道没了（不结算伤害），对面那道的画面也没了；
## 对面机器上同样判一遍。局域网的延迟下两边结果基本一致。故意不写 class_name。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const NODE_NAME := "FjClash"

const EVEN := 0.72              # 轻的 / 重的 ≥ 这个 = 同归于尽
## 两道都是「碎弹」（一化三分出来的、万剑的小剑：重量都不到 SOLID）就互相穿过去、不撞 —— 只有整道的法术（或绕身的盾）才挡得住弹幕。
## （2026-12-01 组合矩阵：三才对三才 12 秒对撞 39 回、双方加起来掉了 4 点血，碎弹互相抵光了谁也打不着谁）
const SOLID := 0.8
const FX_PER_FRAME := 6

var _list: Array = []
var _fields: Array = []         # 驻阵（剑冢 / 冰刺阵）：会拦路过的敌方弹幕
var intercepts := 0             # 自检用：阵一共拦下几道
var _fx_n := 0
var clashes := 0                # 自检用：一共撞了几回
var last: Dictionary = {}       # 自检用：上一回的结果 {a, b, out}


static func inst() -> Node:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var n := Vfx.root.get_node_or_null(NODE_NAME)
	if n == null:
		n = (load("res://scripts/fajue/fj_clash.gd") as GDScript).new()
		n.name = NODE_NAME
		n.process_mode = Node.PROCESS_MODE_ALWAYS
		Vfx.root.add_child(n)
	return n


static func add(p: Node3D) -> void:
	var c := inst()
	if c != null:
		(c.get("_list") as Array).append(p)


static func remove(p: Node3D) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	var c := Vfx.root.get_node_or_null(NODE_NAME)
	if c != null:
		(c.get("_list") as Array).erase(p)


static func add_field(f: Node3D) -> void:
	var c := inst()
	if c != null:
		(c.get("_fields") as Array).append(f)


static func remove_field(f: Node3D) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	var c := Vfx.root.get_node_or_null(NODE_NAME)
	if c != null:
		(c.get("_fields") as Array).erase(f)


## 现在场上的飞行物（守方查「什么东西正朝我飞来」用）
static func live() -> Array:
	var c := inst()
	if c == null:
		return []
	return c.get("_list")


func _ready() -> void:
	process_priority = 60      # 在所有飞行物挪完之后


func _process(_dt: float) -> void:
	_fx_n = 0
	if _list.is_empty():
		return
	var alive: Array = []
	for p: Variant in _list:
		if is_instance_valid(p) and bool((p as Node).call("clashable")):
			alive.append(p)
	if alive.size() < 2:
		_field_pass(alive)      # 只有一道在飞也要过阵
		_sync_prev()
		return
	for i in alive.size():
		var a: Node3D = alive[i]
		if not bool(a.call("clashable")):
			continue
		var ta := int(a.call("team"))
		for j in range(i + 1, alive.size()):
			var b: Node3D = alive[j]
			if not bool(b.call("clashable")) or not bool(a.call("clashable")):
				continue
			var tb := int(b.call("team"))
			if ta < 0 or tb < 0 or ta == tb:
				continue
			if maxf(float(a.call("weight")), float(b.call("weight"))) < SOLID and not bool(a.call("shielding")) and not bool(b.call("shielding")):
				continue
			var hit := _sweep(a, b)
			if hit.is_empty():
				continue
			_resolve(a, b, hit["pos"] as Vector3)
	_field_pass(alive)
	_sync_prev()


## 驻阵拦弹幕：敌方的法术飞进阵里就被斩 / 冻下来（阵有一份「耐久」，拦一道扣一道的重量，扣完阵破）
func _field_pass(alive: Array) -> void:
	if _fields.is_empty():
		return
	for f: Variant in _fields:
		if not is_instance_valid(f) or not bool((f as Node).call("guarding")):
			continue
		var ft := int((f as Node).call("team"))
		if ft < 0:
			continue
		for v: Variant in alive:
			if not is_instance_valid(v):
				continue
			var p := v as Node3D
			if not bool(p.call("clashable")):
				continue
			var pt := int(p.call("team"))
			if pt < 0 or pt == ft:
				continue
			if bool((f as Node).call("covers", p.global_position, p.get("born"))):
				intercepts += 1
				(f as Node).call("intercept", p)
				if not bool((f as Node).call("guarding")):
					break


func _sync_prev() -> void:
	for p: Variant in _list:
		if is_instance_valid(p):
			(p as Node3D).set("cprev", (p as Node3D).global_position)


## 这一帧 a、b 各自从 prev 走到现在：相对运动求最近点。碰上了返回 {pos}
func _sweep(a: Node3D, b: Node3D) -> Dictionary:
	var a0: Vector3 = a.get("cprev")
	var b0: Vector3 = b.get("cprev")
	var a1 := a.global_position
	var b1 := b.global_position
	var r := float(a.call("clash_r")) + float(b.call("clash_r"))
	var d0 := a0 - b0
	var dv := (a1 - a0) - (b1 - b0)
	var vv := dv.length_squared()
	var t := 0.0
	if vv > 1e-8:
		t = clampf(-d0.dot(dv) / vv, 0.0, 1.0)
	var dm := (d0 + dv * t).length()
	if dm > r:
		return {}
	var pa := a0.lerp(a1, t)
	var pb := b0.lerp(b1, t)
	return {"pos": pa.lerp(pb, 0.5)}


func _resolve(a: Node3D, b: Node3D, at: Vector3) -> void:
	var wa := float(a.call("weight"))
	var wb := float(b.call("weight"))
	var sa := str(a.call("spell"))
	var sb := str(b.call("spell"))
	clashes += 1
	var out := ""
	# 冰撞剑
	if sa != sb:
		var ice: Node3D = a if sa == "ice" else b
		var sword: Node3D = b if sa == "ice" else a
		var wi := float(ice.call("weight"))
		var ws := float(sword.call("weight"))
		if wi >= ws * 0.7:
			sword.call("clash_freeze_drop", at)
			ice.call("clash_weaken", ws * 0.6, at)
			out = "冰冻剑"
		else:
			ice.call("clash_break", at, (sword.global_position - ice.global_position))
			sword.call("clash_weaken", wi * 0.8, at)
			out = "剑斩冰"
		_fx(at, (a.global_position - b.global_position), sa, sb, minf(wa, wb), maxf(wa, wb), out)
		_feel(a, b, maxf(wa, wb), false)
		last = {"a": sa, "b": sb, "out": out}
		return
	var heavy: Node3D = a if wa >= wb else b
	var light: Node3D = b if wa >= wb else a
	var wh := maxf(wa, wb)
	var wl := minf(wa, wb)
	var anchor := bool(heavy.call("anchored"))
	if int(heavy.call("pierces")) > 0 and wh >= wl * 2.0:
		heavy.call("clash_pierce", wl, at)
		light.call("clash_break", at, (heavy.global_position - light.global_position))
		out = "穿"
	elif wl >= wh * EVEN and not anchor:
		a.call("clash_break", at, (b.global_position - a.global_position))
		b.call("clash_break", at, (a.global_position - b.global_position))
		out = "同归"
	else:
		light.call("clash_break", at, (heavy.global_position - light.global_position))
		heavy.call("clash_weaken", wl * (0.25 if anchor else 0.85), at)
		out = "压制"
	_fx(at, (a.global_position - b.global_position), sa, sb, wl, wh, out)
	_feel(a, b, wh, out == "同归")
	last = {"a": sa, "b": sb, "out": out}


## 本机主角的法术撞上了：镜头轻轻一顿（同归 / 重的更明显）
func _feel(a: Node3D, b: Node3D, wh: float, even: bool) -> void:
	for p: Node3D in [a, b]:
		if not is_instance_valid(p) or not bool(p.call("local_owned")):
			continue
		var c: RefCounted = p.get("ctx")
		c.call("trauma", (0.06 if not even else 0.1) * clampf(sqrt(wh), 1.0, 2.2))
		if even and wh > 1.4:
			c.call("hitstop", 0.035)
		return


## 撞上那一下的画面：同归 = 一团亮的火星 + 一圈空间波动；压制 = 小一点；冰 = 碎冰屑
func _fx(at: Vector3, axis: Vector3, sa: String, sb: String, wl: float, wh: float, out: String) -> void:
	_fx_n += 1
	if _fx_n > FX_PER_FRAME or not FjFx.ok():
		return
	var k := clampf(sqrt(wh), 0.8, 2.4)
	var even := out == "同归"
	var d := axis.normalized() if axis.length_squared() > 1e-6 else Vector3.FORWARD
	var up := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var side := d.cross(up).normalized()
	# 弹幕对撞是斗法的核心：十几米外也要一眼看到「撞上了」—— 一个交叉的亮十字 + 两把往外迸的火星 + 一圈空间波动
	var hot := Color(1.0, 0.96, 0.86)
	var cross := side.rotated(d, 0.9) if absf(side.dot(d)) < 0.99 else up
	if sa == "sword" or sb == "sword":
		var col: Color = FjFx.pal("sword")["col"]
		Vfx.glint(at, hot, (1.7 if even else 1.2) * k)
		CgFx.cut(at, side, (3.4 if even else 2.4) * k, col, false, 0.05, 1.1)
		CgFx.cut(at, cross, (2.6 if even else 1.8) * k, col, false, 0.04, 0.9)
		Vfx.line_sparks(at, side, Color(1.0, 0.92, 0.75), 9 if not Vfx.lite else 5, 13.0, 70.0, 0.32)
		Vfx.line_sparks(at, -side, Color(1.0, 0.92, 0.75), 9 if not Vfx.lite else 5, 13.0, 70.0, 0.32)
		CgFx.needles(at, side, 1, col, false, 2.2 * k, 0.26, 0.07, 12 if even else 7)
	if sa == "ice" or sb == "ice":
		var icol: Color = FjFx.pal("ice")["col"]
		Vfx.glint(at, Color(0.9, 1.0, 1.0), (1.5 if even else 1.1) * k)
		FjFx.fragments(at, "ice", 5 if Vfx.lite else 8, 9.0 * k, 0.36, Vector3.UP * 0.3, 0.45)
		CgFx.needles(at, up, 1, icol, false, 2.0 * k, 0.3, 0.07, 10)
	Vfx.space_ring(at, (1.7 if even else 1.2) * k, Color(1.0, 0.9, 0.7), 0.34, 0.05 if even else 0.035)
	if even and wl > 1.4 and not Vfx.lite:
		CgFx.ring_warp(at, d, 1.6 * k, Color(1.0, 0.9, 0.7), 0.36, 0.05)
	# 声音：轻的「铮」、重的（两边都在 1.6 以上或者同归里有一方很重）换低沉的长铮，带冰的再叠一声脆裂
	var vol := -6.0 + 3.0 * (k - 1.0)
	var big := wh > 1.8 and (even or wl > 1.2)
	if sa == "sword" or sb == "sword":
		Sfx.play("fj_clash_big" if big else "fj_clash", vol, randf_range(0.92, 1.12) - 0.08 * (k - 1.0))
	if sa == "ice" or sb == "ice":
		Sfx.play("fj_ice_clash", vol - (3.0 if sa != sb else 0.0), randf_range(0.95, 1.15))
