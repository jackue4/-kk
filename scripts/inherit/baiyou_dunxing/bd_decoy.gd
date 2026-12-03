extends "res://scripts/combat/combatant.gd"
## 白幽遁形（2026-12-02）的「雾影」：雾遁 / 千雾 / 鬼影重重留在原地的假身。你的英雄网格按当前姿势拷一份（原样材质 —— 看上去「你还站在那儿」），
## 外面叠一层雾的描边（bd_mist mode 1：月白轮廓 + 一丝磷青，看久了认得出是雾）。站 life 秒，到时从脚往上散成雾；被打一下就炸成雾。
##   · 本机：给野怪当诱饵（raid_mob.decoy 认 is_alive / center / mob_hit），自己的攻击打不到它（不进 combat_foes）
##   · 联机（对面屏幕上，kit.remote_fx 的 FX_DECOY 建）：进 combat_foes 组 —— 对面的自动索敌 / 空战锁定会挑中它（真身隐身被跳过），
##     名牌就是你的名字；他一打上来它就炸成雾（只在他那边，不发包）。这就是「骗走对面一次出手」
## 接口照 combatant.gd（Proj.targets / hud / 镜头锁定按鸭子类型调的那一套都有）。故意不写 class_name。

const BdFx := preload("res://scripts/inherit/baiyou_dunxing/bd_fx.gd")

var aw := false
var life := 3.0
var age := 0.0
var c_off := Vector3(0.0, 1.0, 0.0)      # 脚底到身体中心
var hits := 0                             # 被打了几下（自检）
var _om: ShaderMaterial = null
var _body: Node3D = null
var _gone := false
var _near_a := 1.0


## src = 要拷的英雄（VoxelHero，脚底为原点）；foe = 进不进 combat_foes（联机那边进）
static func make(src: Node3D, aw_on: bool, sec: float, foe := false, nm := "", center_off := Vector3(0.0, 1.0, 0.0)) -> Node3D:
	if not BdFx.ok() or src == null or not is_instance_valid(src):
		return null
	var d: Node3D = (load("res://scripts/inherit/baiyou_dunxing/bd_decoy.gd") as GDScript).new()
	d.set("aw", aw_on)
	d.set("life", sec)
	d.set("c_off", center_off)
	d.set("kind", "decoy")
	d.set("display_name", nm)
	d.set("hp", 1.0)
	d.set("max_hp", 1.0)
	d.set("body_r", 0.3)
	d.name = "BdDecoy"
	Vfx.root.add_child(d)
	d.global_position = src.global_position
	d.call("set_foe", foe)
	d.call("_build", src)
	return d


func _build(src: Node3D) -> void:
	var r := BdFx.ghost_copy(src, aw, true, true)
	_body = r[0]
	_om = r[1]
	if _body != null:
		_body.reparent(self, true)
	BdFx.puff(global_position + Vector3.UP * 0.4, 0.7, aw, 0.8, 0.3, 0.8)


func center() -> Vector3:
	return global_position + c_off


func is_alive() -> bool:
	return not _gone and age < life and is_inside_tree() and not is_queued_for_deletion()


## 野怪打到它（raid_mob 的诱饵约定）
func mob_hit(_dmg: float, _dir: Vector3, _mob: Node, _heavy: bool) -> void:
	hits += 1
	pop()


## 对面的玩家打到它（combatant 约定）：炸成雾
func _take(_info: Dictionary, _from: Node) -> int:
	if _gone:
		return -1
	hits += 1
	pop()
	return 0


func _process(dt: float) -> void:
	if _gone:
		return
	age += dt
	if _om != null:
		_om.set_shader_parameter("flash", 0.15 + 0.1 * sin(age * 5.0))
	# 贴着镜头的时候淡掉（冲出去之后雾影常常就在镜头跟前，会糊半屏；手册第七条）
	var cam := get_viewport().get_camera_3d()
	if cam != null and _body != null:
		var na := clampf((cam.global_position.distance_to(center()) - 2.0) / 2.5, 0.12, 1.0)
		if absf(na - _near_a) > 0.02:
			_near_a = na
			BdFx.ghost_alpha_set(_body, na)
	if age >= life:
		_dissolve()


## 到时：从脚往上散成雾（三团雾一团接一团往上冒，身子淡掉）
func _dissolve() -> void:
	if _gone:
		return
	_gone = true
	set_foe(false)
	var c := global_position
	for k in 3:
		BdFx.puff(c + Vector3.UP * (0.3 + 0.55 * float(k)), 0.6, aw, 0.9, 0.5, 0.85, 0.1 * float(k))
	var tw := create_tween()
	tw.set_parallel(true)
	if _body != null:
		tw.tween_method(func(x: float) -> void:
			if is_instance_valid(_body):
				BdFx.ghost_alpha_set(_body, x), 1.0, 0.0, 0.4)
	if _om != null:
		tw.tween_property(_om, "shader_parameter/alpha", 0.0, 0.4)
	tw.chain().tween_callback(queue_free)


## 被打：一下炸成雾
func pop() -> void:
	if _gone:
		return
	_gone = true
	set_foe(false)
	BdFx.mist_burst(center(), 1.8, aw)
	if _body != null:
		_body.visible = false
	var tw := create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(queue_free)


## 立刻收掉（传承结束 / 自检清场）
func clear(fade := true) -> void:
	if fade:
		_dissolve()
	else:
		_gone = true
		queue_free()
