extends Node
## 法诀 · 破法：AI 修士怎么接主角飞过去的法术 —— 按它的水平掷骰子：弹反（法术换主人、掉头飞回来）/ 挡下（法术碎掉）/ 硬吃。
## 挂在 fj_ai.gd 下面，每帧扫一遍「正朝它飞来的敌方法术」（FjClash.live()），每道只掷一次。
## 主角自己没有这一手（防御键 2026-12-23 去掉了）：靠闪避、对撞和驻阵。
## 故意不写 class_name。

const FjClash := preload("res://scripts/fajue/fj_clash.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const CombatWord := preload("res://scripts/combat_word.gd")
const Sfx := preload("res://scripts/sfx.gd")

const TEAM := 1
const REACH := 2.3              # 离身体多近开始判（另加法术自己的半径）

var foe: Node3D                 # 守方
var ctx: RefCounted             # 它自己的法诀 ctx（弹反之后法术归它）
var skill := 0.5                # 水平 0 ~ 1
var force := ""                 # 自检：每道都按这个来（parry / block / none）

var parried := 0                # 自检用
var blocked := 0
var _seen := {}                 # 每道法术只掷一次骰子 {实例号: 结果}


static func for_ai(foe_v: Node3D, c: RefCounted, skill_v: float) -> Node:
	var g: Node = (load("res://scripts/fajue/fj_guard.gd") as GDScript).new()
	g.set("foe", foe_v)
	g.set("ctx", c)
	g.set("skill", skill_v)
	g.name = "FjGuard"
	return g


func _process(_dt: float) -> void:
	if foe == null or not is_instance_valid(foe) or not FjFx.ok():
		return
	var c: Vector3 = foe.call("center") if foe.has_method("center") else foe.global_position + Vector3(0.0, 1.0, 0.0)
	for v: Variant in FjClash.live():
		if not is_instance_valid(v):
			continue
		var p := v as Node3D
		if not bool(p.call("clashable")):
			continue
		var pt := int(p.call("team"))
		if pt < 0 or pt == TEAM:
			continue
		var to := c - p.global_position
		var d := to.length()
		if d > REACH + float(p.call("clash_r")):
			continue
		var pdir: Vector3 = p.get("_dir")
		if d > 1.2 and pdir.dot(to) <= 0.0:
			continue          # 擦身而过的不管
		match _roll(p.get_instance_id()):
			"parry":
				_reflect(p)
			"block":
				_block(p, c, -to.normalized())


func _roll(id: int) -> String:
	if not _seen.has(id):
		if _seen.size() >= 64:
			_seen.clear()
		var r := randf()
		_seen[id] = "parry" if r < skill * 0.32 else ("block" if r < skill * 0.32 + skill * 0.42 else "none")
		if force != "":
			_seen[id] = force
	return str(_seen[id])


## 挡下：身前荡一圈、法术碎掉
func _block(p: Node3D, c: Vector3, from: Vector3) -> void:
	blocked += 1
	var at := c + from * 0.9
	p.call("clash_break", at, -from)
	CgFx.ring_warp(at, from, 1.3, Color(0.85, 0.92, 1.0), 0.3, 0.05)
	Vfx.glint(at, Color(1.0, 0.97, 0.9), 0.8)
	Vfx.line_sparks(at, from, Color(1.0, 0.93, 0.8), 6, 8.0, 70.0, 0.25)
	Sfx.play("fj_block", -4.0, randf_range(0.95, 1.1))


## 弹反：换主人、掉头飞回放它的人
func _reflect(p: Node3D) -> void:
	parried += 1
	var src := _source_of(p)
	var at := p.global_position
	var back: Vector3
	if src != null and is_instance_valid(src):
		var sc: Vector3 = src.call("center") if src.has_method("center") else src.global_position + Vector3(0.0, 1.0, 0.0)
		back = (sc - at).normalized()
	else:
		back = -(p.get("_dir") as Vector3)
	p.call("convert_to", ctx, src, back)
	var gold := Color(1.0, 0.86, 0.5)
	CgFx.ring_warp(at, back, 1.7, gold, 0.36, 0.065)
	Vfx.glint(at, Color(1.0, 0.95, 0.75), 1.4)
	CgFx.needles(at, back, 3, gold, false, 2.2, 0.26, 0.07, 10)
	Vfx.space_ring(at, 1.4, gold, 0.34, 0.05)
	CombatWord.pop("反", at + Vector3(0.0, 0.9, 0.0), gold, 0.9)
	Sfx.play("fj_parry", -2.0, randf_range(0.97, 1.05))


## 这道法术是谁放的：联机队友的画面 = 离它出手点最近的那个木偶，其余 = ctx.who
func _source_of(p: Node3D) -> Node3D:
	var pc: RefCounted = p.get("ctx")
	if pc == null:
		return null
	if bool(pc.get("ghost")):
		return (load("res://scripts/fajue/fj_peers.gd") as GDScript).call("puppet_near", pc.get("anchor"), 30.0)
	var w: Variant = pc.get("who")
	return w if is_instance_valid(w) else null
