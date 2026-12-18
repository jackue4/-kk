// PH-01 车库：没解锁的车盖一层暗色剪影（只描一圈冷色轮廓光），解锁时一道黄绿光带从下往上扫过、把车露出来。
// 用法：车身每块网格的 material_overlay 挂这一份；cut = 世界高度，低于它的已经露出来，高于它的还是剪影。
// 和车身同一深度会打架（一半露底色）：每个顶点沿视线往镜头挪 pull 米，稳稳盖在上面
// （车模型有缩放，沿法线外扩在模型坐标里不准；视线方向挪跟缩放、渲染器都无关）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform float cut = -10.0;
uniform float amt = 1.0;
uniform float pull = 0.015;
uniform vec3 body = vec3(0.03, 0.035, 0.055);
uniform vec3 rim = vec3(0.42, 0.52, 0.95);
uniform vec3 glow = vec3(0.83, 0.93, 0.21);
varying float wy;

vec3 enc(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz *= 1.0 - pull / max(length(vp.xyz), 0.2);
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 c = mix(body, rim, fres * 0.85);
	float d = wy - cut;
	float band = 1.0 - smoothstep(0.0, 0.14, abs(d));
	float sil = step(0.0, d);
	c = mix(c, glow * 1.35, band);
	ALBEDO = enc(c);
	ALPHA = clamp(max(sil, band * 0.9), 0.0, 1.0) * amt;
}
