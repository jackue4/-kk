extends RefCounted
## 2026-12-07 命中漫画星芒（_tasks/air_cine/PLAN.md 第二期；参照 MIGHTREYA 录像：每一下命中都有一颗白色尖刺星芒，重手外面再放黑色墨线）。
## 公告板一片（shaders/comic_hit.gdshader），贴着命中点、画在最上层，按游戏时间走 —— 顿帧那几帧它正好停在最大，像漫画定格。
##   ComicHit.burst(pos, color, heavy, size)   size = 星芒外径（米）；heavy 带墨线放射、留得久一点
## 手机档（Vfx.lite）照样一片：一个面片、没有噪声，开销可以忽略。

const SHADER := preload("res://shaders/comic_hit.gdshader")
const LIFE := 0.09             # 轻击：留多久（游戏秒）
const LIFE_HEAVY := 0.15
static var _quad: QuadMesh = null


static func burst(pos: Vector3, color: Color, heavy := false, size := 1.4) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	if _quad == null:
		_quad = QuadMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.render_priority = 4
	m.set_shader_parameter("rim_col", Color(1.0, 0.92, 0.7).lerp(color, 0.55))
	m.set_shader_parameter("seed", randf() * 100.0)
	m.set_shader_parameter("spikes", float(randi_range(8, 11) if heavy else randi_range(6, 8)))
	m.set_shader_parameter("rot", randf() * TAU)
	m.set_shader_parameter("rays", 1.0 if heavy else 0.0)
	m.set_shader_parameter("k", 0.0)
	mi.material_override = m
	Vfx.root.add_child(mi)
	mi.global_position = pos
	var sz := size / 0.62 * 0.5 * 2.0      # 尖刺最长到面片半径的 0.62（外面一圈留给重手的墨线）：面片按这个放大，星芒外径 ≈ size
	mi.scale = Vector3.ONE * sz * 0.55
	var life := LIFE_HEAVY if heavy else LIFE
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * sz, life * 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/k", 1.0, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)
