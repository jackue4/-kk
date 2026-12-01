extends Node3D
## 金刚佛掌「法天象地」的法相（2026-11-30）：主角自己的蒙皮模型复制一份（同一副骨架），放大 3.5 倍、半透青铜，
## 站在主角身后半步；每帧把主角骨架上的骨骼姿势原样抄过来（主角出掌它也出掌）。本机（kit_fozhang）和联机木偶（fozhang_look.set_form）共用。
## 用法：var f := Faxiang.make(hero, aw)（hero = VoxelHero；没有皮肤模型 —— 方块人 / --block-hero —— 返回 null，玩法照旧、只是没有法相）；
##       f.set_aw(aw) 换配色；f.flash() 出掌亮一下；f.dismiss(fade) 散去（淡完自己释放）；f.hand_pos(right) 法相的手在哪（画面用）。
## 挂在 Vfx.root 下（不跟着主角的节点树走：主角被藏起来 / 换皮时不连带）；主角没了 / 皮换了就自己散掉。
## 材质：深度底（fozhang_faxiang_depth）+ 半透明（fozhang_faxiang，next_pass、render_priority 高一级）。
## 故意不写 class_name：用 preload 引用。

const SH_BODY := preload("res://shaders/fozhang_faxiang.gdshader")
const SH_DEPTH := preload("res://shaders/fozhang_faxiang_depth.gdshader")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const Def := preload("res://scripts/inherit/fozhang/def_fozhang.gd")

const SCALE := 3.5          # 比主角大多少
const BACK := 2.2           # 站在主角身后多远（米，水平）
const SIDE := 2.6           # 往主角左边挪多少（镜头架偏右肩，画面左边留着空：法相站在那儿，不糊在画面正中）
const DROP := 0.6           # 往下沉多少（脚比主角低：身子从人头顶后面高高地冒出来）
const LOW_FADE := Vector2(0.8, 1.9)     # 法相局部高度（米，脚底起）这一段往下淡掉：胯以上整个上半身都在，腿不从镜头前擦过
const NEAR_FADE := Vector2(2.5, 5.0)    # 离镜头这么近就淡掉（法相大，镜头就在它跟前）
const RISE_T := 0.45        # 升起用时
const AW_RIM := Color(1.0, 0.8, 0.45)
const N_RIM := Color(1.0, 0.86, 0.55)

var src: Node3D = null      # 跟着谁（VoxelHero）
var aw := false
var _skin: Node = null      # 它身上的 HeroSkin（换皮了就散）
var _src_sk: Skeleton3D = null
var _src_model: Node3D = null
var _sk: Skeleton3D = null
var _model: Node3D = null
var _mat: ShaderMaterial = null
var _mat_d: ShaderMaterial = null
var _a := 0.0               # 当前显隐
var _want := 1.0
var _fade_rate := 1.0 / RISE_T
var _rise := 0.0            # 升起的进度（0 = 还在地下）
var _flash := 0.0
var _dying := false
var _nb := 0
var _wr: WeakRef = null


## 照 hero 的皮肤建一尊（没有皮肤模型返回 null）。建好就挂到 Vfx.root 下、从 0 慢慢升起
static func make(hero: Node3D, aw_on: bool, parent: Node = null) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	var sk_node: Variant = hero.get("skin")
	if not (sk_node is Node) or not is_instance_valid(sk_node):
		return null
	var key := str((sk_node as Node).get("key"))
	var ssk: Variant = (sk_node as Node).get("_sk")
	if key == "" or not (ssk is Skeleton3D):
		return null
	var ps: PackedScene = HeroSkin._scene(key)
	if ps == null:
		return null
	var me: Node3D = (load("res://scripts/inherit/fozhang/faxiang.gd") as GDScript).new()
	me.name = "Faxiang"
	var par: Node = parent if parent != null else Vfx.root
	if par == null or not is_instance_valid(par):
		return null
	par.add_child(me)
	if not me.call("_setup", hero, sk_node, ssk, ps, aw_on):
		me.queue_free()
		return null
	return me


func _setup(hero: Node3D, skin: Node, ssk: Skeleton3D, ps: PackedScene, aw_on: bool) -> bool:
	src = hero
	_wr = weakref(hero)
	_skin = skin
	_src_sk = ssk
	# 主角那边的模型根（HeroSkin 的直接子节点）：它的全局变换 = 皮肤在世界里的样子（含模型自己的缩放）
	var n: Node = ssk
	while n != null and n.get_parent() != skin:
		n = n.get_parent()
	_src_model = n as Node3D
	if _src_model == null:
		return false
	_model = ps.instantiate() as Node3D
	for ap: AnimationPlayer in _model.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)
		ap.free()
	add_child(_model)
	_sk = HeroSkin._skeleton(_model)
	if _sk == null or _sk.get_bone_count() != ssk.get_bone_count():
		return false
	_nb = _sk.get_bone_count()
	_mat_d = ShaderMaterial.new()
	_mat_d.shader = SH_DEPTH
	_mat = ShaderMaterial.new()
	_mat.shader = SH_BODY
	_mat.render_priority = 1
	_mat_d.next_pass = _mat
	_mat.set_shader_parameter("unit", 1.0)
	_mat.set_shader_parameter("low_fade", LOW_FADE)
	_mat_d.set_shader_parameter("low_fade", LOW_FADE)
	_mat.set_shader_parameter("near_fade", NEAR_FADE)
	_mat_d.set_shader_parameter("near_fade", NEAR_FADE)
	_mat.set_shader_parameter("body_a", 0.42)
	_mat.set_shader_parameter("sutra", 0.5)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _mat_d
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 200.0
		# 经文行距按米排：网格局部单位 → 米（模型节点链上的缩放 × 法相的放大）
		var sc := 1.0
		var c: Node = mi
		while c != null and c != _model.get_parent():
			if c is Node3D:
				sc *= (c as Node3D).scale.x
			c = c.get_parent()
		var u := sc * SCALE * float(HeroSkin.profile(str(skin.get("key"))).get("scale", 1.0))
		_mat.set_shader_parameter("unit", u)
		_mat_d.set_shader_parameter("unit", u)
	set_aw(aw_on)
	_a = 0.0
	_apply_alpha()
	process_priority = 6      # 在 HeroSkin（5）摆完骨骼之后抄
	_follow(0.0)
	return true


func set_aw(on: bool) -> void:
	aw = on
	if _mat == null:
		return
	_mat.set_shader_parameter("bronze", Def.CHIJIN if on else Def.BRONZE)
	_mat.set_shader_parameter("rim_col", AW_RIM if on else N_RIM)
	_mat.set_shader_parameter("inner", Color(0.62, 0.2, 0.16) if on else Def.TANZI)


## 出掌 / 挨打那一下亮一下
func flash(v := 1.0) -> void:
	_flash = maxf(_flash, v)


## 散去：fade 秒淡完、释放
func dismiss(fade := 0.35) -> void:
	_dying = true
	_want = 0.0
	_fade_rate = 1.0 / maxf(fade, 0.01)


func alive() -> bool:
	return not _dying


## 法相的手（画面：出掌的光、掌印从哪推出去）
func hand_pos(right := true) -> Vector3:
	if _sk == null or _src_sk == null:
		return global_position + Vector3.UP * 4.0
	var nm := "hand_r" if right else "hand_l"
	var hn: Variant = src.get(nm) if is_instance_valid(src) else null
	if hn is Node3D:
		# 主角手的位置按同样的放大映射过来
		return _map((hn as Node3D).global_position)
	return global_position + Vector3.UP * 4.0


## 主角身上的一点 → 法相身上对应的那一点
func _map(p: Vector3) -> Vector3:
	if not is_instance_valid(src):
		return p
	var anchor := src.global_position
	return anchor + (p - anchor) * SCALE + _offset()


func _offset() -> Vector3:
	var b := src.global_basis.z if is_instance_valid(src) else Vector3.BACK
	b.y = 0.0
	b = b.normalized() if b.length_squared() > 1e-4 else Vector3.BACK
	var r := src.global_basis.x if is_instance_valid(src) else Vector3.RIGHT
	r.y = 0.0
	r = r.normalized() if r.length_squared() > 1e-4 else Vector3.RIGHT
	return b * BACK - r * SIDE - Vector3.UP * (DROP + (1.0 - _rise) * 4.0)


func _apply_alpha() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("alpha", _a)
	_mat_d.set_shader_parameter("alpha", _a)
	_mat.set_shader_parameter("flash", _flash)


func _process(dt: float) -> void:
	if _wr == null or _wr.get_ref() == null or not is_instance_valid(src) or not is_instance_valid(_skin) or src.get("skin") != _skin:
		queue_free()      # 主角没了 / 换了皮：骨架对不上，直接收
		return
	_a = move_toward(_a, _want, dt * _fade_rate)
	_rise = move_toward(_rise, 1.0, dt / RISE_T)
	_flash = move_toward(_flash, 0.0, dt * 4.0)
	_apply_alpha()
	if _dying and _a <= 0.001:
		queue_free()
		return
	visible = src.is_visible_in_tree() and _a > 0.002
	if visible:
		_follow(dt)


func _follow(_dt: float) -> void:
	if _src_model == null or not is_instance_valid(_src_model):
		return
	var g := _src_model.global_transform
	var anchor := src.global_position
	_model.global_transform = Transform3D(g.basis.scaled(Vector3.ONE * SCALE), anchor + (g.origin - anchor) * SCALE + _offset())
	for b in _nb:
		_sk.set_bone_pose_position(b, _src_sk.get_bone_pose_position(b))
		_sk.set_bone_pose_rotation(b, _src_sk.get_bone_pose_rotation(b))
