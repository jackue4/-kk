extends RefCounted
## 头顶的 3D 小血条（2026-12-17 负责人：「小怪战斗，玩家战斗时的小血条都没有替换……替换成新的ui风格」）。
## 和屏幕上的 slim_bar.gd 同一个样子：胶囊、深色细描边、深色空槽、左 → 右渐变填充、上沿一道淡高光、填充前沿一道亮线。
## 一块朝着镜头的面片 + 一个着色器画完（不用贴图、不用 SubViewport），透视里不压字、不被墙挡（不做深度测试）。
## 用在队友 / 联机队友木偶 / 友方飞剑客 / 召出来的龙头顶；敌人的血在目标牌上（target_tag.gd），不挂这个。
## 用法：var b := SlimBar3D.make(1.1, 0.085, 颜色) → add_child(b)；值变了 SlimBar3D.set_k(b, 比例)；换色 set_col。
## 故意不写 class_name：const SlimBar3D := preload("res://scripts/vivid/slim_bar_3d.gd")。

const EDGE := Color(0.05, 0.055, 0.08, 0.92)
const TRACK := Color(0.03, 0.035, 0.06, 0.62)

const CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, blend_mix, shadows_disabled, fog_disabled;

uniform float k = 1.0;
uniform vec4 col : source_color = vec4(1.0);
uniform vec4 col2 : source_color = vec4(1.0);
uniform vec4 edge : source_color = vec4(0.05, 0.055, 0.08, 0.92);
uniform vec4 track : source_color = vec4(0.03, 0.035, 0.06, 0.62);
uniform vec2 bar = vec2(1.1, 0.085);
uniform float ew = 0.022;

void vertex() {
	// 朝镜头（保留节点自己的缩放）
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float capsule(vec2 p, vec2 s) {
	float r = s.y * 0.5;
	vec2 q = abs(p) - vec2(s.x * 0.5 - r, 0.0);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 quad = bar + vec2(ew * 2.0);
	vec2 p = (UV - vec2(0.5)) * quad;
	p.y = -p.y;
	float d = capsule(p, bar);
	float aa = max(fwidth(d), 1e-5);
	float outer = 1.0 - smoothstep(ew - aa, ew + aa, d);      // 描边外沿
	float inner = 1.0 - smoothstep(-aa, aa, d);                // 槽内
	float fx = clamp((p.x + bar.x * 0.5) / bar.x, 0.0, 1.0);
	float kk = clamp(k, 0.0, 1.0);
	float on = 1.0 - smoothstep(kk - aa / bar.x, kk + aa / bar.x, fx);
	vec4 fill = mix(col, col2, fx);
	float gy = (p.y / bar.y) + 0.5;                             // 0 = 下沿，1 = 上沿
	fill.rgb = mix(fill.rgb, vec3(1.0), 0.3 * smoothstep(0.55, 0.85, gy) * (1.0 - smoothstep(0.85, 0.98, gy)));
	float tip = (1.0 - smoothstep(0.0, 0.035, abs(fx - kk))) * step(0.001, kk) * step(kk, 0.999);
	fill.rgb = mix(fill.rgb, vec3(1.0), 0.65 * tip);
	vec4 c = mix(track, fill, on);
	c = mix(edge, c, inner);
	ALBEDO = c.rgb;
	ALPHA = c.a * outer;
}
"""

static var _shader: Shader = null


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	return _shader


## 一根头顶细条（w × h 米，不含描边）；col2 不给 = 和 col 同色
static func make(w: float, h: float, col: Color, col2 := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var ew := h * 0.26
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w + ew * 2.0, h + ew * 2.0)
	mi.mesh = qm
	var m := ShaderMaterial.new()
	m.shader = shader()
	m.render_priority = 3
	m.set_shader_parameter("bar", Vector2(w, h))
	m.set_shader_parameter("ew", ew)
	m.set_shader_parameter("edge", EDGE)
	m.set_shader_parameter("track", TRACK)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("k", 1.0)
	set_col(mi, col, col2)
	return mi


## 填充比例（0~1）；值没变不写材质
static func set_k(mi: MeshInstance3D, v: float) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	v = clampf(v, 0.0, 1.0)
	if absf(float(mi.get_meta("k", -1.0)) - v) < 0.0005:
		return
	mi.set_meta("k", v)
	(mi.material_override as ShaderMaterial).set_shader_parameter("k", v)


static func k_of(mi: MeshInstance3D) -> float:
	return float(mi.get_meta("k", 1.0)) if mi != null and is_instance_valid(mi) else -1.0


static func set_col(mi: MeshInstance3D, c: Color, c2 := Color(0, 0, 0, 0)) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("col2", c2 if c2.a > 0.0 else c.lightened(0.18))
